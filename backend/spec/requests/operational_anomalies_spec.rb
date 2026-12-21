require "rails_helper"

RSpec.describe "Bounded operational anomaly API", type: :request do
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand:) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(:identity_user_record, brand_id: brand.id, username: "operational-anomaly-owner",
      password:, password_confirmation: password)
  end
  let!(:workforce_membership) { create_permission_profile_membership(user: owner, branch:) }

  it "returns a branch-scoped Vietnamese anomaly snapshot without internal identifiers" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")

    get "/api/v1/branches/#{branch.id}/operational-anomalies?window_days=7",
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data")).to include(
      "window_days" => 7,
      "cancellations" => [],
      "reprints" => [],
      "expired_drafts" => [],
      "cash_variances" => []
    )
    expect(response.body).not_to include("exception", "capability", "actor_id")
  end

  it "rejects an invalid reporting window without widening the scope" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")

    get "/api/v1/branches/#{branch.id}/operational-anomalies?window_days=0",
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "message")).to eq("Khoảng thời gian báo cáo không hợp lệ.")
  end

  private

  def sign_in_owner
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: owner.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    cookie = session_cookie_from(response)
    csrf = response.parsed_body.dig("session", "csrf_token")
    select_permission_profile_branch(membership: workforce_membership, csrf_token: csrf, cookie:)
    cookie
  end

  def grant_workforce_capability(action_code)
    grant_permission_profile_capability(membership: workforce_membership, capability: action_code)
  end
end
