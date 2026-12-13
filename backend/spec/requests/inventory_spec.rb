require "rails_helper"

RSpec.describe "Inventory API", type: :request do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      username: "stage-d-inventory-owner",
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

  it "creates a Branch-scoped material and returns an explicitly uninitialized position" do
    cookie, csrf = sign_in_owner
    grant_owner_mfa("pos.inventory.manage")
    grant_owner_mfa("pos.inventory.read")

    post "/api/v1/branches/#{branch.id}/inventory/materials",
      params: {
        data: {
          code: "SYNTH_HTTP",
          name: "Synthetic HTTP material",
          material_kind: "ingredient",
          category: "synthetic_test_only",
          base_unit: "g",
          purchase_unit: "kg",
          purchase_to_base_factor: "1000",
          provenance_classification: "pending_verification",
          provenance_reference: "synthetic-request-spec"
        }
      },
      headers: mutation_headers(cookie, csrf, "stage-d-material-create-http-0001"),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "code" => "SYNTH_HTTP",
      "base_unit" => "g",
      "purchase_to_base_factor" => "1000.0"
    )

    get "/api/v1/branches/#{branch.id}/inventory", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "positions", 0)).to include(
      "state" => "not_initialized",
      "quantity" => "0.0",
      "average_unit_cost_vnd" => nil
    )
    expect(response.parsed_body.dig("data", "attributes")).not_to have_key("cost_visibility")
    expect(response.parsed_body.dig("data", "attributes", "movement_page")).to include(
      "limit" => 50,
      "next_cursor" => nil
    )
  end

  it "rejects malformed or oversized movement pagination input" do
    cookie, = sign_in_owner
    grant_owner_mfa("pos.inventory.read")

    get "/api/v1/branches/#{branch.id}/inventory?movement_cursor=invalid",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")

    get "/api/v1/branches/#{branch.id}/inventory?movement_limit=201",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")
  end

  it "fails closed without Session MFA and keeps cost visibility separately authorized" do
    cookie, = sign_in_owner

    get "/api/v1/branches/#{branch.id}/inventory", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:forbidden)

    grant_owner_mfa("pos.inventory.read")
    get "/api/v1/branches/#{branch.id}/inventory", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)

    get "/api/v1/branches/#{branch.id}/inventory/cost-report", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:forbidden)

    grant_owner_mfa("pos.inventory.cost.read")
    get "/api/v1/branches/#{branch.id}/inventory/cost-report", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "valuation_method" => "moving_weighted_average",
      "inventory_value_assurance" => "verified_internal_source"
    )
  end

  it "requires action-bound step-up before Recipe approval" do
    cookie, csrf = sign_in_owner
    grant_owner_mfa("pos.inventory.approve")

    post "/api/v1/branches/#{branch.id}/inventory/recipes/#{SecureRandom.uuid}/approvals",
      params: { data: {} },
      headers: mutation_headers(cookie, csrf, "stage-d-recipe-approve-http-0001").merge(
        "If-Match" => %Q("v0")
      ),
      as: :json

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body.dig("error", "code")).to eq("action_step_up_required")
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

  def mutation_headers(cookie, csrf, idempotency_key)
    {
      "Cookie" => cookie,
      "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => csrf,
      "Idempotency-Key" => idempotency_key
    }
  end
end
