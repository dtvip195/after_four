require "rails_helper"

RSpec.describe "Inventory API", type: :request do
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:other_brand) { create(:brand_record) }
  let(:other_branch) { create(:branch_record, brand: other_brand) }
  let(:peer_branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, brand_id: brand.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      brand_id: brand.id,
      username: "stage-d-inventory-owner",
      password: password,
      password_confirmation: password
    )
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let!(:workforce_membership) do
    create_permission_profile_membership(user: owner, branch:)
  end

  it "creates a Branch-scoped material and returns an explicitly uninitialized position" do
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.inventory.manage")
    grant_workforce_capability("pos.inventory.read")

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
    grant_workforce_capability("pos.inventory.read")

    get "/api/v1/branches/#{branch.id}/inventory?movement_cursor=invalid",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")

    get "/api/v1/branches/#{branch.id}/inventory?movement_limit=201",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")
  end

  it "fails closed without grants and keeps cost visibility separately authorized" do
    cookie, = sign_in_owner

    get "/api/v1/branches/#{branch.id}/inventory", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)

    grant_workforce_capability("pos.inventory.read")
    get "/api/v1/branches/#{branch.id}/inventory", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)

    get "/api/v1/branches/#{branch.id}/inventory/cost-report", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)

    grant_workforce_capability("pos.inventory.cost.read")
    get "/api/v1/branches/#{branch.id}/inventory/cost-report", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "valuation_method" => "moving_weighted_average",
      "inventory_value_assurance" => "verified_internal_source"
    )
  end

  it "does not expand inventory reads to an unselected Branch or foreign Brand" do
    cookie, = sign_in_owner
    grant_workforce_capability("pos.inventory.read")

    get "/api/v1/branches/#{branch.id}/inventory", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include("positions")

    [ peer_branch, other_branch ].each do |unselected_branch|
      get "/api/v1/branches/#{unselected_branch.id}/inventory",
        headers: { "Cookie" => cookie }
      expect(response).to have_http_status(:not_found), response.body
      expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
    end
  end

  it "uses the Permission Profile capability without a separate workforce MFA step" do
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.inventory.approve")

    post "/api/v1/branches/#{branch.id}/inventory/recipes/#{SecureRandom.uuid}/approvals",
      params: { data: {} },
      headers: mutation_headers(cookie, csrf, "stage-d-recipe-approve-http-0001").merge(
        "If-Match" => %Q("v0")
      ),
      as: :json

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  private

  def sign_in_owner
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: owner.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    csrf = response.parsed_body.dig("session", "csrf_token")
    select_permission_profile_branch(membership: workforce_membership, csrf_token: csrf, cookie:)
    [ cookie, csrf ]
  end

  def grant_workforce_capability(action_code)
    grant_permission_profile_capability(membership: workforce_membership, capability: action_code)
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
