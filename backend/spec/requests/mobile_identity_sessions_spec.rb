require "rails_helper"

RSpec.describe "Mobile Identity sessions", type: :request do
  let(:organization) { create(:organization_record) }
  let(:password) { "correct horse battery staple" }
  let!(:user) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      username: "mobile-staff",
      password: password,
      password_confirmation: password
    )
  end

  def sign_in
    post "/api/v1/mobile/session",
      params: {
        organization_id: organization.id,
        username: user.username,
        password: password
      },
      headers: { "REMOTE_ADDR" => "198.51.100.77" },
      as: :json
  end

  it "issues a no-store opaque bearer credential without changing the web cookie contract" do
    sign_in

    expect(response).to have_http_status(:created)
    session = response.parsed_body.fetch("session")
    expect(session).to include(
      "user_id" => user.id,
      "organization_id" => organization.id
    )
    expect(session.fetch("id")).to match(Identity::Application::Contracts::SafeFailureReference::UUID_PATTERN)
    expect(session.fetch("token")).to match(/\A#{Regexp.escape(session.fetch('id'))}\.[-_A-Za-z0-9]{32,128}\z/)
    expect(Time.iso8601(session.fetch("idle_expires_at"))).to be <
      Time.iso8601(session.fetch("absolute_expires_at"))
    expect(response.headers["Set-Cookie"]).to be_blank
    expect(response.headers["Cache-Control"]).to include("no-store")
    expect(response.headers["Pragma"]).to eq("no-cache")
  end

  it "hydrates and revokes the current mobile session with its bearer credential" do
    sign_in
    token = response.parsed_body.dig("session", "token")
    authorization = { "Authorization" => "Bearer #{token}" }

    get "/api/v1/mobile/session", headers: authorization
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("session", "user_id")).to eq(user.id)
    expect(response.parsed_body.dig("session", "token")).to be_nil

    delete "/api/v1/mobile/session", headers: authorization
    expect(response).to have_http_status(:no_content)

    get "/api/v1/mobile/session", headers: authorization
    expect(response).to have_http_status(:unauthorized)
  end

  it "validates a restored bearer credential without renewing its server session" do
    sign_in
    token = response.parsed_body.dig("session", "token")
    session_id = response.parsed_body.dig("session", "id")
    persisted_session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find(session_id)
    renewal_attributes = %w[last_seen_at idle_expires_at lock_version updated_at]
    before_hydration = persisted_session.attributes.slice(*renewal_attributes)

    get "/api/v1/mobile/session", headers: { "Authorization" => "Bearer #{token}" }

    expect(response).to have_http_status(:ok)
    expect(persisted_session.reload.attributes.slice(*renewal_attributes)).to eq(before_hydration)
  end

  it "rejects expired and account-revoked bearer credentials" do
    sign_in
    token = response.parsed_body.dig("session", "token")
    session_id = response.parsed_body.dig("session", "id")
    authorization = { "Authorization" => "Bearer #{token}" }
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord
      .where(id: session_id).update_all(idle_expires_at: 1.second.ago)

    get "/api/v1/mobile/session", headers: authorization
    expect(response).to have_http_status(:unauthorized)

    sign_in
    active_token = response.parsed_body.dig("session", "token")
    user.update!(status: "suspended")

    get "/api/v1/mobile/session", headers: { "Authorization" => "Bearer #{active_token}" }
    expect(response).to have_http_status(:unauthorized)
  end

  it "supports fail-closed client rotation by revoking the previous credential" do
    sign_in
    previous_token = response.parsed_body.dig("session", "token")
    sign_in
    replacement_token = response.parsed_body.dig("session", "token")

    delete "/api/v1/mobile/session", headers: { "Authorization" => "Bearer #{previous_token}" }
    expect(response).to have_http_status(:no_content)

    get "/api/v1/mobile/session", headers: { "Authorization" => "Bearer #{previous_token}" }
    expect(response).to have_http_status(:unauthorized)
    get "/api/v1/mobile/session", headers: { "Authorization" => "Bearer #{replacement_token}" }
    expect(response).to have_http_status(:ok)
  end

  it "fails closed for invalid bearer syntax and never falls back to a valid browser cookie" do
    post "/api/v1/auth/session",
      params: { organization_id: organization.id, username: user.username, password: password },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    cookie = response.headers.fetch("Set-Cookie").split(";", 2).first

    get "/api/v1/mobile/session",
      headers: { "Cookie" => cookie, "Authorization" => "Basic invalid" }
    expect(response).to have_http_status(:unauthorized)

    get "/api/v1/mobile/session", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:unauthorized)
  end

  it "does not grant access to the separate Platform Root session surface" do
    sign_in
    token = response.parsed_body.dig("session", "token")

    get "/api/v1/platform/root/session", headers: { "Authorization" => "Bearer #{token}" }

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
  end

  it "uses the same generic authentication failure and password rate-limiting boundary" do
    post "/api/v1/mobile/session",
      params: {
        organization_id: organization.id,
        username: user.username,
        password: "wrong password value"
      },
      headers: { "REMOTE_ADDR" => "203.0.113.77" },
      as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    expect(response.parsed_body.to_s).not_to include(user.id, user.username)
    expect(response.headers["Cache-Control"]).to include("no-store")
  end
end
