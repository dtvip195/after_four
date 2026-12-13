require "rails_helper"

RSpec.describe "Branch availability API", type: :request do
  self.use_transactional_tests = false

  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      username: "stage-c-availability-owner",
      password: password,
      password_confirmation: password
    )
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let!(:role_assignment) do
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: owner.id,
      organization_id: organization.id,
      role_code: "owner",
      effective_from: now - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
  end
  let!(:variant) { create_sellable_variant }

  after do
    connection = ActiveRecord::Base.connection
    truncate_guards.each do |table, trigger|
      connection.execute("ALTER TABLE public.#{table} DISABLE TRIGGER #{trigger}")
    end
    connection.execute("TRUNCATE TABLE public.organizations CASCADE")
  ensure
    truncate_guards.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE public.#{table} ENABLE TRIGGER #{trigger}")
    end
  end

  it "fails closed without exact authority and conceals cross-Branch state" do
    cookie, = sign_in_owner

    get "/api/v1/branches/#{branch.id}/catalog/availability", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:forbidden)

    grant_owner_mfa("pos.catalog.availability.read")
    get "/api/v1/branches/#{branch.id}/catalog/availability", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", 0, "id")).to eq(variant.id)

    other_branch = create(:branch_record, brand: brand)
    get "/api/v1/branches/#{other_branch.id}/catalog/availability", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data")).to be_empty
  end

  it "stockouts and restores authoritatively while preserving accepted and recoverable Draft Orders" do
    cookie, csrf = sign_in_owner
    %w[
      pos.catalog.availability.manage pos.orders.create pos.orders.update pos.orders.confirm
    ].each { |capability| grant_owner_mfa(capability) }

    accepted_order = create_order_with_item(cookie, csrf, "accepted")
    confirm_order(cookie, csrf, accepted_order.fetch(:id), accepted_order.fetch(:version), "accepted")
    draft_order = create_order_with_item(cookie, csrf, "draft")

    post "/api/v1/branches/#{branch.id}/catalog/variants/#{variant.id}/availability-changes",
      params: {
        data: {
          available: false,
          reason: "Hết hạt rang cho ca hiện tại",
          expected_restored_at: (now + 2.hours).iso8601
        }
      },
      headers: mutation_headers(
        cookie,
        csrf,
        idempotency_key: "stage-c-stockout-request-0001",
        etag: %Q("v0")
      ),
      as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("ETag")).to eq(%Q("v1"))
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "available" => false,
      "reason" => "Hết hạt rang cho ca hiện tại"
    )

    post "/api/v1/branches/#{branch.id}/catalog/variants/#{variant.id}/availability-changes",
      params: {
        data: {
          available: false,
          reason: "Hết hạt rang cho ca hiện tại",
          expected_restored_at: (now + 2.hours).iso8601
        }
      },
      headers: mutation_headers(
        cookie,
        csrf,
        idempotency_key: "stage-c-stockout-request-0001",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")

    post "/api/v1/branches/#{branch.id}/catalog/variants/#{variant.id}/availability-changes",
      params: {
        data: {
          available: false,
          reason: "Lý do xung đột",
          expected_restored_at: (now + 2.hours).iso8601
        }
      },
      headers: mutation_headers(
        cookie,
        csrf,
        idempotency_key: "stage-c-stockout-request-0001",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    accepted_snapshot = Orders::Infrastructure::Persistence::OrderRecord.find(accepted_order.fetch(:id))
    expect(accepted_snapshot).to have_attributes(status: "confirmed", total_amount: 33_000)

    post "/api/v1/branches/#{branch.id}/orders/#{draft_order.fetch(:id)}/confirmations",
      params: {},
      headers: mutation_headers(
        cookie,
        csrf,
        idempotency_key: "stage-c-stale-draft-confirm-0001",
        etag: %Q("v#{draft_order.fetch(:version)}")
      ),
      as: :json
    expect(response).not_to have_http_status(:ok)
    expect(Orders::Infrastructure::Persistence::OrderRecord.find(draft_order.fetch(:id)))
      .to have_attributes(status: "draft", total_amount: 33_000)

    post "/api/v1/branches/#{branch.id}/catalog/variants/#{variant.id}/availability-changes",
      params: { data: { available: true, reason: nil, expected_restored_at: nil } },
      headers: mutation_headers(
        cookie,
        csrf,
        idempotency_key: "stage-c-stock-restore-0001",
        etag: %Q("v1")
      ),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "available")).to be(true)
    expect(Catalog::Infrastructure::Persistence::BranchAvailabilityEventRecord
      .where(branch_id: branch.id, catalog_variant_id: variant.id).order(:occurred_at)
      .pluck(:available)).to eq([ false, true ])
    expect(Catalog::Infrastructure::Persistence::BranchMenuRecord.find_by!(branch_id: branch.id))
      .to have_attributes(publication_status: "published", publication_revision: 1)
  end

  private

  def sign_in_owner
    post "/api/v1/auth/session",
      params: { organization_id: organization.id, username: owner.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    [
      response.headers.fetch("Set-Cookie").split(";", 2).first,
      response.parsed_body.dig("session", "csrf_token")
    ]
  end

  def grant_owner_mfa(action_code)
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find_by!(user_id: owner.id)
    Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.create!(
      session_id: session.id,
      user_id: owner.id,
      organization_id: organization.id,
      branch_id: nil,
      action_code: action_code,
      factor_class: "test",
      verified_at: now - 1.minute,
      expires_at: now + 5.minutes
    )
  end

  def create_order_with_item(cookie, csrf, label)
    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway", currency_code: "VND" } },
      headers: mutation_headers(
        cookie,
        csrf,
        idempotency_key: "stage-c-#{label}-order-create-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    order_id = response.parsed_body.dig("data", "id")

    post "/api/v1/branches/#{branch.id}/orders/#{order_id}/items",
      params: { data: { variant_id: variant.id, selections: {}, quantity: 1 } },
      headers: mutation_headers(
        cookie,
        csrf,
        idempotency_key: "stage-c-#{label}-item-create-0001",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    { id: order_id, version: response.parsed_body.dig("data", "version") }
  end

  def confirm_order(cookie, csrf, order_id, version, label)
    post "/api/v1/branches/#{branch.id}/orders/#{order_id}/confirmations",
      params: {},
      headers: mutation_headers(
        cookie,
        csrf,
        idempotency_key: "stage-c-#{label}-confirm-0001",
        etag: %Q("v#{version}")
      ),
      as: :json
    expect(response).to have_http_status(:ok), response.body
  end

  def mutation_headers(cookie, csrf, idempotency_key:, etag: nil)
    {
      "Cookie" => cookie,
      "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => csrf,
      "Idempotency-Key" => idempotency_key
    }.tap { |headers| headers["If-Match"] = etag if etag }
  end

  def create_sellable_variant
    category = create(:category_record, brand_record: brand, name: "Coffee")
    product = create(:product_record, category: category, name: "Cold Brew")
    created_variant = create(
      :product_variant_record,
      product: product,
      name: "Regular",
      customer_visible: true
    )
    Catalog::Infrastructure::Persistence::ProductRecord.transaction do
      category.update!(lifecycle_status: "active")
      created_variant.update!(lifecycle_status: "active", is_default: true)
      product.update!(lifecycle_status: "active")
    end
    create(
      :catalog_branch_assortment_record,
      branch_record: branch,
      variant_record: created_variant,
      included: true,
      available: true
    )
    create(
      :catalog_price_version_record,
      branch_record: branch,
      variant_record: created_variant,
      amount_minor: 33_000,
      lifecycle_status: "published",
      effective_from: now - 1.hour,
      submitted_at: now - 3.hours,
      published_at: now - 2.hours,
      publication_decision_reference: SecureRandom.uuid
    )
    Catalog::Infrastructure::Persistence::BranchMenuRecord.create!(
      organization_id: organization.id,
      brand_id: brand.id,
      branch_id: branch.id,
      publication_status: "published",
      published_at: now - 30.minutes,
      publication_revision: 1
    )
    created_variant
  end

  def truncate_guards
    [
      %w[audit_events audit_events_reject_truncate],
      %w[bank_transfer_beneficiary_configurations bank_beneficiary_configurations_reject_truncate],
      %w[business_action_assurances business_action_assurances_reject_truncate],
      %w[business_authentication_events business_authentication_events_reject_truncate],
      %w[brand_owner_memberships brand_owner_memberships_reject_truncate],
      %w[employee_branch_assignments employee_branch_assignments_reject_truncate],
      %w[employees employees_reject_truncate],
      %w[owner_membership_decisions owner_membership_decisions_reject_truncate],
      %w[owner_membership_proposals owner_membership_proposals_reject_truncate],
      %w[organization_audit_events organization_audit_events_reject_truncate],
      %w[platform_administration_events platform_administration_events_reject_truncate],
      %w[role_assignments role_assignments_reject_truncate],
      %w[session_mfa_assurances session_mfa_assurances_reject_truncate],
      %w[user_employee_links user_employee_links_reject_truncate]
    ]
  end
end
