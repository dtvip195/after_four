require "rails_helper"

RSpec.describe "Catalog administration API", type: :request do
  self.use_transactional_tests = false

  before do
    @now = Time.now.utc.change(usec: 0)
    @organization = create(:organization_record)
    @organization_ids = [ @organization.id ]
    @brand = create(:brand_record, organization: @organization)
    @branch = create(:branch_record, brand: @brand)
    @approver = create(:identity_user_record, organization_id: @organization.id)
    @owner = create(
      :identity_user_record,
      organization_id: @organization.id,
      username: "catalog-owner-#{SecureRandom.hex(4)}",
      password: password,
      password_confirmation: password
    )
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: @owner.id,
      organization_id: @organization.id,
      role_code: "owner",
      effective_from: @now - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: @approver.id
    )
    @cookie, @csrf = sign_in_owner
  end

  after do
    clean_catalog_request_fixture
  end

  it "creates a Draft Category from trusted Owner authority and atomic audit" do
    grant_mfa("catalog.category.manage")

    post "/api/v1/brands/#{@brand.id}/catalog/categories",
      params: { data: { code: " coffee ", name: "Coffee", position: 1 } },
      headers: mutation_headers

    expect(response).to have_http_status(:created)
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "code" => "COFFEE",
      "lifecycle_status" => "draft",
      "brand_id" => @brand.id
    )
    event_id = response.parsed_body.dig("meta", "audit_event_id")
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.find(event_id)
    ).to have_attributes(event_type: "catalog.category.changed", actor_user_id: @owner.id)
  end

  it "ignores client actor, role, Organization, and capability claims" do
    post "/api/v1/brands/#{@brand.id}/catalog/categories",
      params: {
        actor_id: SecureRandom.uuid,
        role: "owner",
        organization_id: @organization.id,
        capability: "catalog.category.manage",
        data: { code: "TEA", name: "Tea" }
      },
      headers: mutation_headers

    expect(response).to have_http_status(:forbidden)
    expect(Catalog::Infrastructure::Persistence::CategoryRecord.where(code: "TEA")).to be_empty
  end

  it "conceals cross-Organization Brand and Branch resources" do
    other_organization = create(:organization_record)
    @organization_ids << other_organization.id
    other_brand = create(:brand_record, organization: other_organization)
    other_branch = create(:branch_record, brand: other_brand)
    grant_mfa("catalog.read")

    get "/api/v1/brands/#{other_brand.id}/catalog-administration",
      params: { branch_id: other_branch.id },
      headers: { "Cookie" => @cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  it "returns only the authenticated Organization's bounded Brand and Branch context" do
    grant_mfa("catalog.read")

    get "/api/v1/catalog-contexts", headers: { "Cookie" => @cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "id")).to eq(@organization.id)
    expect(response.parsed_body.dig("data", "attributes", "brands")).to eq([
      {
        "id" => @brand.id,
        "name" => @brand.name,
        "branches" => [
          {
            "id" => @branch.id,
            "name" => @branch.name,
            "timezone_name" => @branch.timezone_name
          }
        ]
      }
    ])
  end

  it "exposes immutable Price provenance for Owner publication review" do
    category = create(:category_record, brand_record: @brand)
    product = create(:product_record, category: category)
    variant = create(:product_variant_record, product: product)
    price = create(
      :catalog_price_version_record,
      branch_record: @branch,
      variant_record: variant,
      actor_record: @owner
    )
    grant_mfa("catalog.read")

    get "/api/v1/brands/#{@brand.id}/catalog-administration",
      params: { branch_id: @branch.id },
      headers: { "Cookie" => @cookie }

    expect(response).to have_http_status(:ok)
    represented = response.parsed_body.dig("data", "attributes", "price_versions").sole
    expect(represented).to include(
      "id" => price.id,
      "created_by_actor_id" => @owner.id,
      "creation_request_id" => price.creation_request_id,
      "creation_provenance_status" => "future_actor_bound"
    )
  end

  it "creates an idempotent draft Price and blocks unresolved publication" do
    category = create(:category_record, brand_record: @brand)
    product = create(:product_record, category: category)
    variant = create(:product_variant_record, product: product)
    request_id = SecureRandom.uuid
    grant_mfa("catalog.price.manage")
    payload = {
      data: {
        variant_id: variant.id,
        amount_minor: "9007199254740993",
        effective_from: (@now + 1.day).iso8601
      }
    }

    post "/api/v1/brands/#{@brand.id}/branches/#{@branch.id}/catalog/price-versions",
      params: payload,
      headers: mutation_headers.merge("Idempotency-Key" => request_id)
    expect(response).to have_http_status(:created)
    expect(response.headers["ETag"]).to eq('"v0"')
    expect(response.headers["Idempotent-Replayed"]).to eq("false")
    expect(response.parsed_body.dig("data", "attributes", "amount_minor")).to eq("9007199254740993")
    creation_audit_event_id = response.parsed_body.dig("meta", "audit_event_id")
    creation_audit_event_count = Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
      organization_id: @organization.id
    ).count
    price = Catalog::Infrastructure::Persistence::PriceVersionRecord.find_by!(
      creation_request_id: request_id
    )
    expect(Catalog::Infrastructure::Persistence::PriceVersionRecord.where(creation_request_id: request_id).count).to eq(1)

    post "/api/v1/brands/#{@brand.id}/branches/#{@branch.id}/catalog/price-versions/#{price.id}/submissions",
      headers: mutation_headers.merge("If-Match" => %Q("v#{price.lock_version}"))
    expect(response).to have_http_status(:ok)
    price.reload

    post "/api/v1/brands/#{@brand.id}/branches/#{@branch.id}/catalog/price-versions",
      params: payload,
      headers: mutation_headers.merge("Idempotency-Key" => request_id)
    expect(response).to have_http_status(:created)
    expect(response.headers["Idempotent-Replayed"]).to eq("true")
    expect(response.headers["ETag"]).to eq('"v0"')
    expect(response.parsed_body.dig("meta", "audit_event_id")).to eq(creation_audit_event_id)
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
        organization_id: @organization.id
      ).count
    ).to eq(creation_audit_event_count + 1)
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "amount_minor" => "9007199254740993",
      "lifecycle_status" => "draft",
      "lock_version" => 0
    )

    grant_mfa("catalog.price.publish")
    post "/api/v1/brands/#{@brand.id}/branches/#{@branch.id}/catalog/price-versions/#{price.id}/publications",
      headers: mutation_headers.merge("If-Match" => %Q("v#{price.lock_version}"))

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("policy_decision_required")
    expect(price.reload).to have_attributes(lifecycle_status: "submitted", published_at: nil)
  end

  it "preserves bigint Price amounts exactly and rejects noncanonical money JSON" do
    category = create(:category_record, brand_record: @brand)
    product = create(:product_record, category: category)
    variant = create(:product_variant_record, product: product)
    grant_mfa("catalog.price.manage")
    path = "/api/v1/brands/#{@brand.id}/branches/#{@branch.id}/catalog/price-versions"
    base = { variant_id: variant.id, effective_from: (@now + 2.days).iso8601 }

    post path,
      params: { data: base.merge(amount_minor: "9223372036854775807") },
      headers: mutation_headers.merge("Idempotency-Key" => "opaque-price-key-maximum"),
      as: :json
    expect(response).to have_http_status(:created)
    expect(response.parsed_body.dig("data", "attributes", "amount_minor"))
      .to eq("9223372036854775807")

    [ 1, "+1", "01", "0", "-1", "1.0", "1e3", " 1", "1 ", "9223372036854775808" ].each do |amount|
      post path,
        params: { data: base.merge(amount_minor: amount) },
        headers: mutation_headers.merge("Idempotency-Key" => "invalid-money-#{SecureRandom.hex(8)}"),
        as: :json
      expect(response).to have_http_status(:unprocessable_content),
        "#{amount.inspect} returned #{response.status}: #{response.body}"
    end
  end

  it "accepts opaque idempotency keys and rejects invalid lengths or conflicting reuse" do
    category = create(:category_record, brand_record: @brand)
    product = create(:product_record, category: category)
    variant = create(:product_variant_record, product: product)
    grant_mfa("catalog.price.manage")
    path = "/api/v1/brands/#{@brand.id}/branches/#{@branch.id}/catalog/price-versions"
    payload = {
      data: {
        variant_id: variant.id,
        amount_minor: "33000",
        effective_from: (@now + 3.days).iso8601
      }
    }
    key = "opaque-key-not-a-uuid"

    post path, params: payload, headers: mutation_headers.merge("Idempotency-Key" => key)
    expect(response).to have_http_status(:created)

    post path,
      params: { data: payload.fetch(:data).merge(amount_minor: "34000") },
      headers: mutation_headers.merge("Idempotency-Key" => key)
    expect(response).to have_http_status(:conflict)

    [ "short", "x" * 201 ].each do |invalid_key|
      post path, params: payload,
        headers: mutation_headers.merge("Idempotency-Key" => invalid_key)
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  it "requires the canonical quoted If-Match precondition and rejects stale versions" do
    category = create(:category_record, brand_record: @brand)
    grant_mfa("catalog.category.manage")
    path = "/api/v1/brands/#{@brand.id}/catalog/categories/#{category.id}"

    patch path,
      params: { data: { name: "Without precondition" } },
      headers: mutation_headers
    expect(response).to have_http_status(:unprocessable_content)

    patch path,
      params: { data: { name: "Bare version" } },
      headers: mutation_headers.merge("If-Match" => "0")
    expect(response).to have_http_status(:unprocessable_content)

    patch path,
      params: { data: { name: "Stale version" } },
      headers: mutation_headers.merge("If-Match" => '"v9"')
    expect(response).to have_http_status(:conflict)

    patch path,
      params: { data: { name: "Canonical version" } },
      headers: mutation_headers.merge("If-Match" => '"v0"')
    expect(response).to have_http_status(:ok)
    expect(response.headers["ETag"]).to eq('"v1"')
  end

  it "cancels an unpublished Price with atomic reason evidence" do
    category = create(:category_record, brand_record: @brand)
    product = create(:product_record, category: category)
    variant = create(:product_variant_record, product: product)
    price = create(
      :catalog_price_version_record,
      branch_record: @branch,
      variant_record: variant
    )
    grant_mfa("catalog.price.manage")

    post "/api/v1/brands/#{@brand.id}/branches/#{@branch.id}/catalog/price-versions/#{price.id}/cancellations",
      params: { data: { reason: "Incorrect amount requires replacement" } },
      headers: mutation_headers.merge("If-Match" => %Q("v#{price.lock_version}"))

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "lifecycle_status" => "cancelled"
    )
    event = Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.find(
      response.parsed_body.dig("meta", "audit_event_id")
    )
    expect(event.metadata).to include(
      "operation" => "price_cancel",
      "reason" => "Incorrect amount requires replacement"
    )
  end

  it "requires publication capability for Published Price cancellation and remains fail-closed" do
    category = create(:category_record, brand_record: @brand)
    product = create(:product_record, category: category)
    variant = create(:product_variant_record, product: product)
    price = create(
      :catalog_price_version_record,
      branch_record: @branch,
      variant_record: variant,
      lifecycle_status: "published",
      submitted_at: @now - 2.hours,
      published_at: @now - 1.hour,
      publication_decision_reference: SecureRandom.uuid
    )
    path = "/api/v1/brands/#{@brand.id}/branches/#{@branch.id}/catalog/price-versions/#{price.id}/cancellations"
    headers = mutation_headers.merge("If-Match" => %Q("v#{price.lock_version}"))
    grant_mfa("catalog.price.manage")

    post path, params: { data: { reason: "Withdraw" } }, headers: headers
    expect(response).to have_http_status(:forbidden)
    expect(price.reload.lifecycle_status).to eq("published")

    grant_mfa("catalog.price.publish")
    post path, params: { data: { reason: "Withdraw" } }, headers: headers
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("policy_decision_required")
    expect(price.reload.lifecycle_status).to eq("published")
  end

  it "denies Branch Staff commercial mutation even with exact-action MFA evidence" do
    staff = create(
      :identity_user_record,
      organization_id: @organization.id,
      username: "catalog-staff-#{SecureRandom.hex(4)}",
      password: password,
      password_confirmation: password
    )
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: staff.id,
      organization_id: @organization.id,
      brand_id: @brand.id,
      branch_id: @branch.id,
      role_code: "staff",
      effective_from: @now - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: @owner.id
    )
    post "/api/v1/auth/session",
      params: {
        organization_id: @organization.id,
        username: staff.username,
        password:
      },
      headers: { "Origin" => "http://localhost:5173" }
    staff_cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    staff_csrf = response.parsed_body.dig("session", "csrf_token")
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find_by!(
      user_id: staff.id,
      revoked_at: nil
    )
    Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.create!(
      session_id: session.id,
      user_id: staff.id,
      organization_id: @organization.id,
      branch_id: nil,
      action_code: "catalog.price.manage",
      factor_class: "test",
      verified_at: @now - 1.minute,
      expires_at: @now + 10.minutes
    )

    post "/api/v1/brands/#{@brand.id}/branches/#{@branch.id}/catalog/price-versions",
      params: {
        data: {
          variant_id: SecureRandom.uuid,
          amount_minor: "33000",
          effective_from: (@now + 1.day).iso8601
        }
      },
      headers: {
        "Cookie" => staff_cookie,
        "Origin" => "http://localhost:5173",
        "X-CSRF-Token" => staff_csrf,
        "Idempotency-Key" => SecureRandom.uuid
      }

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body.dig("error", "code")).to eq("forbidden")
  end

  it "requires same-origin CSRF evidence for mutations" do
    grant_mfa("catalog.category.manage")

    post "/api/v1/brands/#{@brand.id}/catalog/categories",
      params: { data: { code: "TEA", name: "Tea" } },
      headers: { "Cookie" => @cookie, "Origin" => "http://localhost:5173" }

    expect(response).to have_http_status(:unprocessable_content)
    expect(Catalog::Infrastructure::Persistence::CategoryRecord.where(code: "TEA")).to be_empty
  end

  private

  def password = "correct horse battery staple"

  def sign_in_owner
    post "/api/v1/auth/session",
      params: {
        organization_id: @organization.id,
        username: @owner.username,
        password:
      },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    [
      response.headers.fetch("Set-Cookie").split(";", 2).first,
      response.parsed_body.dig("session", "csrf_token")
    ]
  end

  def grant_mfa(action_code)
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find_by!(
      user_id: @owner.id,
      revoked_at: nil
    )
    Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.find_or_create_by!(
      session_id: session.id,
      user_id: @owner.id,
      organization_id: @organization.id,
      branch_id: nil,
      action_code:
    ) do |assurance|
      assurance.factor_class = "test"
      assurance.verified_at = @now - 1.minute
      assurance.expires_at = @now + 10.minutes
    end
  end

  def mutation_headers
    {
      "Cookie" => @cookie,
      "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => @csrf
    }
  end

  def clean_catalog_request_fixture
    return unless @organization

    connection = ActiveRecord::Base.connection
    protected_triggers.each do |table, trigger|
      connection.execute("ALTER TABLE #{table} DISABLE TRIGGER #{trigger}")
    end

    organization_ids = @organization_ids.uniq
    brand_ids = Organization::Infrastructure::Persistence::BrandRecord
      .where(organization_id: organization_ids).pluck(:id)
    branch_ids = Organization::Infrastructure::Persistence::BranchRecord
      .where(brand_id: brand_ids).pluck(:id)
    user_ids = Identity::Infrastructure::Persistence::UserRecord
      .where(organization_id: organization_ids).pluck(:id)

    Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord
      .where(organization_id: organization_ids).delete_all
    Catalog::Infrastructure::Persistence::BranchMenuRecord.where(branch_id: branch_ids).delete_all
    Catalog::Infrastructure::Persistence::PriceVersionRecord.where(branch_id: branch_ids).delete_all
    Catalog::Infrastructure::Persistence::BranchAssortmentRecord.where(branch_id: branch_ids).delete_all
    Catalog::Infrastructure::Persistence::ModifierApplicationRecord.where(brand_id: brand_ids).delete_all
    Catalog::Infrastructure::Persistence::ModifierOptionRecord.where(brand_id: brand_ids).delete_all
    Catalog::Infrastructure::Persistence::ModifierGroupRecord.where(brand_id: brand_ids).delete_all
    Catalog::Infrastructure::Persistence::ProductVariantRecord.where(brand_id: brand_ids).delete_all
    Catalog::Infrastructure::Persistence::ProductRecord.where(brand_id: brand_ids).delete_all
    Catalog::Infrastructure::Persistence::CategoryRecord.where(brand_id: brand_ids).delete_all
    Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.where(organization_id: organization_ids).delete_all
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord.where(user_id: user_ids).delete_all
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.where(organization_id: organization_ids).delete_all
    Identity::Infrastructure::Persistence::UserRecord.where(id: user_ids).delete_all
    Organization::Infrastructure::Persistence::BranchRecord.where(id: branch_ids).delete_all
    ActiveRecord::Base.transaction do
      Organization::Infrastructure::Persistence::OrganizationRecord.where(id: organization_ids).delete_all
      Organization::Infrastructure::Persistence::BrandRecord.where(id: brand_ids).delete_all
    end
  ensure
    protected_triggers.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE #{table} ENABLE TRIGGER #{trigger}")
    end
  end

  def protected_triggers
    [
      %w[organization_audit_events organization_audit_events_reject_update_delete],
      %w[catalog_branch_menus catalog_branch_menus_purge_forbidden],
      %w[catalog_price_versions catalog_price_versions_purge_forbidden],
      %w[catalog_branch_assortments catalog_branch_assortments_purge_forbidden],
      %w[catalog_modifier_applications catalog_modifier_applications_purge_forbidden],
      %w[catalog_modifier_options catalog_modifier_options_purge_forbidden],
      %w[catalog_modifier_groups catalog_modifier_groups_purge_forbidden],
      %w[product_variants product_variants_purge_forbidden],
      %w[products products_purge_forbidden],
      %w[categories categories_purge_forbidden],
      %w[session_mfa_assurances session_mfa_assurances_protect_history],
      %w[role_assignments role_assignments_protect_history],
      %w[organizations ALL]
    ]
  end
end
