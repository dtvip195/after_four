require "rails_helper"

RSpec.describe "Catalog administration API", type: :request do
  self.use_transactional_tests = false

  before do
    @now = Time.now.utc.change(usec: 0)
    @brand = create(:brand_record)
    @brand_ids = [ @brand.id ]
    @branch = create(:branch_record, brand: @brand)
    @approver = create(:identity_user_record, brand_id: @brand.id)
    @owner = create(
      :identity_user_record,
      brand_id: @brand.id,
      username: "catalog-owner-#{SecureRandom.hex(4)}",
      password: password,
      password_confirmation: password
    )
    @workforce_membership = create_permission_profile_membership(user: @owner, branch: @branch)
    @cookie, @csrf = sign_in_owner
  end

  after do
    clean_catalog_request_fixture
  end

  it "creates a Draft Category from trusted Owner authority and atomic audit" do
    grant_workforce_capability("catalog.category.manage")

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
      Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.find(event_id)
    ).to have_attributes(event_type: "catalog.category.changed", actor_user_id: @owner.id)
  end

  it "creates a Draft Category from a Brand Owner session with retained assignment provenance" do
    owner_password = "owner catalog correct horse battery staple"
    true_owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "catalog-owner-#{SecureRandom.hex(4)}",
      display_name: "Catalog Brand Owner",
      password: owner_password,
      password_confirmation: owner_password,
      password_changed_at: Time.current,
      status: "active",
      activated_at: Time.current
    )
    assignment = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      owner_identity: true_owner,
      brand_id: @brand.id,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )

    post "/api/v1/owner/authentication/verification",
      params: { brand_id: @brand.slug, owner_id: true_owner.owner_code, password: owner_password },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:created), response.body
    owner_csrf = response.parsed_body.dig("session", "csrf_token")
    get "/api/v1/owner/session/branches", as: :json
    branch_context_version = response.parsed_body.dig("data", "attributes", "version")

    patch "/api/v1/owner/session/branch",
      params: { branch_id: @branch.id },
      headers: {
        "Origin" => "http://localhost:5173",
        "X-Owner-CSRF-Token" => owner_csrf,
        "If-Match" => %Q("v#{branch_context_version}")
      },
      as: :json
    expect(response).to have_http_status(:ok), response.body

    post "/api/v1/brands/#{@brand.id}/catalog/categories",
      params: {
        branch_id: @branch.id,
        data: { code: "OWNER", name: "Danh mục Owner" }
      },
      headers: {
        "Origin" => "http://localhost:5173",
        "X-Owner-CSRF-Token" => owner_csrf
      },
      as: :json

    expect(response).to have_http_status(:created), response.body
    category = Catalog::Infrastructure::Persistence::CategoryRecord.find(
      response.parsed_body.dig("data", "id")
    )
    expect(category).to have_attributes(brand_id: @brand.id, code: "OWNER")
    event = Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.find(
      response.parsed_body.dig("meta", "audit_event_id")
    )
    expect(event.actor_user_id).to eq(assignment.id)
  end

  it "ignores client actor, role, Brand, and capability claims" do
    post "/api/v1/brands/#{@brand.id}/catalog/categories",
      params: {
        actor_id: SecureRandom.uuid,
        role: "owner",
        brand_id: @brand.id,
        capability: "catalog.category.manage",
        data: { code: "TEA", name: "Tea" }
      },
      headers: mutation_headers

    expect(response).to have_http_status(:forbidden)
    expect(Catalog::Infrastructure::Persistence::CategoryRecord.where(code: "TEA")).to be_empty
  end

  it "conceals cross-Brand Brand and Branch resources" do
    other_brand = create(:brand_record)
    @brand_ids << other_brand.id
    other_branch = create(:branch_record, brand: other_brand)
    grant_workforce_capability("catalog.read")

    get "/api/v1/brands/#{other_brand.id}/catalog-administration",
      params: { branch_id: other_branch.id },
      headers: { "Cookie" => @cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  it "returns only the authenticated Brand's bounded context through the query" do
    other_brand = create(:brand_record)
    @brand_ids << other_brand.id
    create(:branch_record, brand: other_brand, name: "Foreign query Branch")
    grant_workforce_capability("catalog.read")

    get "/api/v1/catalog-contexts", headers: { "Cookie" => @cookie }

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "id")).to eq(@brand.id)
    expect(response.parsed_body.dig("data", "attributes", "brands")).to include(
      hash_including("id" => @brand.id)
    )
    brands = response.parsed_body.dig("data", "attributes", "brands")
    expect(brands.map { |entry| entry.fetch("id") }).not_to include(other_brand.id)
    expect(response.parsed_body.to_json).not_to include(other_brand.id)
  end

  it "returns only the authenticated Brand's bounded Brand and Branch context" do
    create(:branch_record, brand: @brand, name: "Unassigned active Branch")
    grant_workforce_capability("catalog.read")

    get "/api/v1/catalog-contexts", headers: { "Cookie" => @cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "id")).to eq(@brand.id)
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
    grant_workforce_capability("catalog.read")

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
    grant_workforce_capability("catalog.price.manage")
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
    creation_audit_event_count = Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.where(
      brand_id: @brand.id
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
      Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.where(
        brand_id: @brand.id
      ).count
    ).to eq(creation_audit_event_count + 1)
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "amount_minor" => "9007199254740993",
      "lifecycle_status" => "draft",
      "lock_version" => 0
    )

    grant_workforce_capability("catalog.price.publish")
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
    grant_workforce_capability("catalog.price.manage")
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
    grant_workforce_capability("catalog.price.manage")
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
    grant_workforce_capability("catalog.category.manage")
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
    grant_workforce_capability("catalog.price.manage")

    post "/api/v1/brands/#{@brand.id}/branches/#{@branch.id}/catalog/price-versions/#{price.id}/cancellations",
      params: { data: { reason: "Incorrect amount requires replacement" } },
      headers: mutation_headers.merge("If-Match" => %Q("v#{price.lock_version}"))

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "lifecycle_status" => "cancelled"
    )
    event = Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.find(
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
    grant_workforce_capability("catalog.price.manage")

    post path, params: { data: { reason: "Withdraw" } }, headers: headers
    expect(response).to have_http_status(:forbidden)
    expect(price.reload.lifecycle_status).to eq("published")

    grant_workforce_capability("catalog.price.publish")
    post path, params: { data: { reason: "Withdraw" } }, headers: headers
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("policy_decision_required")
    expect(price.reload.lifecycle_status).to eq("published")
  end

  it "denies a Staff account when its Permission Profile lacks the capability" do
    staff = create(
      :identity_user_record,
      brand_id: @brand.id,
      username: "catalog-staff-#{SecureRandom.hex(4)}",
      password: password,
      password_confirmation: password
    )
    staff_membership = create_permission_profile_membership(user: staff, branch: @branch)
    post "/api/v1/auth/session",
      params: {
        brand_id: @brand.id,
        username: staff.username,
        password:
      },
      headers: { "Origin" => "http://localhost:5173" }
    staff_cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    staff_csrf = response.parsed_body.dig("session", "csrf_token")
    select_permission_profile_branch(
      membership: staff_membership,
      csrf_token: staff_csrf,
      cookie: staff_cookie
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
    grant_workforce_capability("catalog.category.manage")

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
        brand_id: @brand.id,
        username: @owner.username,
        password:
      },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    csrf = response.parsed_body.dig("session", "csrf_token")
    select_permission_profile_branch(
      membership: @workforce_membership,
      csrf_token: csrf,
      cookie:
    )
    [ cookie, csrf ]
  end

  def grant_workforce_capability(action_code)
    grant_permission_profile_capability(membership: @workforce_membership, capability: action_code)
  end

  def mutation_headers
    {
      "Cookie" => @cookie,
      "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => @csrf
    }
  end

  def clean_catalog_request_fixture
    return unless @brand

    connection = ActiveRecord::Base.connection
    protected_triggers.each do |table, trigger|
      connection.execute("ALTER TABLE #{table} DISABLE TRIGGER #{trigger}")
    end

    brand_ids = @brand_ids.uniq
    branch_ids = BrandManagement::Infrastructure::Persistence::BranchRecord
      .where(brand_id: brand_ids).pluck(:id)
    user_ids = Identity::Infrastructure::Persistence::UserRecord
      .where(brand_id: brand_ids).pluck(:id)
    revision_ids = AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord
      .where(brand_id: brand_ids).pluck(:id)
    owner_assignment_ids = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
      .where(brand_id: brand_ids).pluck(:id)
    owner_identity_ids = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
      .where(id: owner_assignment_ids).pluck(:owner_identity_id)

    Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord
      .where(brand_id: brand_ids).delete_all
    Catalog::Infrastructure::Persistence::BranchMenuRecord.where(branch_id: branch_ids).delete_all
    Catalog::Infrastructure::Persistence::PriceVersionRecord.where(branch_id: branch_ids).delete_all
    Catalog::Infrastructure::Persistence::BranchAssortmentRecord.where(branch_id: branch_ids).delete_all
    Catalog::Infrastructure::Persistence::ModifierApplicationRecord.where(brand_id: brand_ids).delete_all
    Catalog::Infrastructure::Persistence::ModifierOptionRecord.where(brand_id: brand_ids).delete_all
    Catalog::Infrastructure::Persistence::ModifierGroupRecord.where(brand_id: brand_ids).delete_all
    Catalog::Infrastructure::Persistence::ProductVariantRecord.where(brand_id: brand_ids).delete_all
    Catalog::Infrastructure::Persistence::ProductRecord.where(brand_id: brand_ids).delete_all
    Catalog::Infrastructure::Persistence::CategoryRecord.where(brand_id: brand_ids).delete_all
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord.where(user_id: user_ids).delete_all
    AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord
      .where(user_id: user_ids).delete_all
    AccessControl::Infrastructure::Persistence::PermissionGrantRecord
      .where(permission_profile_revision_id: revision_ids).delete_all
    AccessControl::Infrastructure::Persistence::ReportPermissionGrantRecord
      .where(permission_profile_revision_id: revision_ids).delete_all
    AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord
      .where(id: revision_ids).delete_all
    AccessControl::Infrastructure::Persistence::PermissionProfileRecord
      .where(brand_id: brand_ids).delete_all
    operational_actor_model = Class.new(ActiveRecord::Base) do
      self.table_name = "operational_actor_references"
    end
    operational_actor_model.where(workforce_user_id: user_ids).delete_all
    Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord
      .where(brand_id: brand_ids).delete_all
    operational_actor_model.where(owner_brand_assignment_id: owner_assignment_ids).delete_all
    Class.new(ActiveRecord::Base) do
      self.table_name = "owner_assignment_history"
    end.where(brand_id: brand_ids).delete_all
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
      .where(id: owner_assignment_ids).delete_all
    Identity::Infrastructure::Persistence::OwnerIdentityRecord
      .where(id: owner_identity_ids).delete_all
    Identity::Infrastructure::Persistence::UserRecord.where(id: user_ids).delete_all
    BrandManagement::Infrastructure::Persistence::BranchRecord.where(id: branch_ids).delete_all
    ActiveRecord::Base.transaction do
      BrandManagement::Infrastructure::Persistence::BrandRecord.where(id: brand_ids).delete_all
      BrandManagement::Infrastructure::Persistence::BrandRecord.where(id: brand_ids).delete_all
    end
  ensure
    protected_triggers.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE #{table} ENABLE TRIGGER #{trigger}")
    end
  end

  def protected_triggers
    [
      %w[brand_audit_events brand_audit_events_reject_update_delete],
      %w[owner_assignment_history owner_assignment_history_immutable],
      %w[owner_brand_assignments owner_brand_assignments_protect_governance],
      %w[catalog_branch_menus catalog_branch_menus_purge_forbidden],
      %w[catalog_price_versions catalog_price_versions_purge_forbidden],
      %w[catalog_branch_assortments catalog_branch_assortments_purge_forbidden],
      %w[catalog_modifier_applications catalog_modifier_applications_purge_forbidden],
      %w[catalog_modifier_options catalog_modifier_options_purge_forbidden],
      %w[catalog_modifier_groups catalog_modifier_groups_purge_forbidden],
      %w[product_variants product_variants_purge_forbidden],
      %w[products products_purge_forbidden],
      %w[categories categories_purge_forbidden],
      %w[brands USER]
    ]
  end
end
