require "rails_helper"

RSpec.describe "Identity sessions", type: :request do
  let(:brand) { create(:brand_record) }
  let(:password) { "correct horse battery staple" }
  let!(:user) do
    create(
      :identity_user_record,
      brand_id: brand.id,
      username: "branch-owner",
      password: password,
      password_confirmation: password
    )
  end
  let(:client_ip) do
    octet = (brand.id.delete("-").to_i(16) % 250) + 1
    "198.51.100.#{octet}"
  end
  let(:origin_headers) do
    { "Origin" => "http://localhost:5173", "REMOTE_ADDR" => client_ip }
  end

  it "discovers no session without changing protected endpoint authorization" do
    get "/api/v1/auth/session-availability"
    expect(response).to have_http_status(:no_content)
    expect(response.headers["Cache-Control"]).to include("no-store")
    expect(response.headers["Vary"]).to include("Cookie")
    get "/api/v1/auth/session"
    expect(response).to have_http_status(:unauthorized)
    get "/api/v1/owner/session"
    expect(response).to have_http_status(:unauthorized)
  end

  it "discovers a verified workforce session without exposing its identity" do
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: user.username, password: password },
      headers: origin_headers
    expect(response).to have_http_status(:created)
    get "/api/v1/auth/session-availability"
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq("kind" => "workforce")
  end

  it "does not treat a malformed cookie as an operational session" do
    cookies[Rails.configuration.x.identity.session_cookie_name] = "invalid-test-cookie"
    get "/api/v1/auth/session-availability"
    expect(response).to have_http_status(:no_content)
    get "/api/v1/auth/session"
    expect(response).to have_http_status(:unauthorized)
  end

  it "logs in with a generic safe response and an opaque protected cookie" do
    post "/api/v1/auth/session",
      params: {
        brand_id: brand.id,
        username: user.username,
        password: password,
        actor_id: SecureRandom.uuid,
        role: "Owner",
        branch_id: SecureRandom.uuid
      },
      headers: origin_headers

    expect(response).to have_http_status(:created)
    expect(response.parsed_body.dig("session", "user_id")).to eq(user.id)
    expect(response.parsed_body.dig("session", "brand_id")).to eq(brand.id)
    expect(response.parsed_body.dig("session", "csrf_token")).to be_present
    set_cookie = Array(response.headers["Set-Cookie"]).join("\n")
    expect(set_cookie).to include("after_four_brand_operational=")
    expect(set_cookie).to include("after_four_csrf=")
    expect(set_cookie.downcase).to include("httponly", "samesite=lax")
    expect(set_cookie).not_to include(user.id, brand.id, "Owner")
    expect(response.headers["Cache-Control"]).to include("no-store")
  end

  it "reads only the authenticated workforce notification inbox" do
    notification_record = Platform::Notifications::Infrastructure::Persistence::NotificationRecord
    notification_record.create!(
      recipient_kind: "workforce",
      recipient_reference: user.id,
      source_event_key: "m1-workforce-notification",
      event_type: "workforce.shift.audit",
      category: "operations",
      severity: "info",
      title: "Thông báo ca làm",
      body: "Bằng chứng hộp thư nhân sự",
      occurred_at: Time.current
    )
    notification_record.create!(
      recipient_kind: "workforce",
      recipient_reference: SecureRandom.uuid,
      source_event_key: "m1-workforce-foreign-notification",
      event_type: "workforce.foreign.audit",
      category: "operations",
      severity: "info",
      title: "Thông báo khác",
      body: "Bằng chứng hộp thư khác",
      occurred_at: Time.current
    )

    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: user.username, password: password },
      headers: origin_headers,
      as: :json
    expect(response).to have_http_status(:created), response.body

    get "/api/v1/workforce/notifications", headers: origin_headers, as: :json

    expect(response).to have_http_status(:ok), response.body
    notifications = response.parsed_body.dig("data", "notifications")
    expect(notifications.map { |item| item.fetch("event_type") }).to include("workforce.shift.audit")
    expect(notifications.map { |item| item.fetch("event_type") }).not_to include("workforce.foreign.audit")
  end

  it "returns a stable Vietnamese failure code for each normal sign-in cause" do
    inactive_brand = create(:brand_record, platform_status: "suspended")
    inactive_user = create(
      :identity_user_record,
      brand_id: brand.id,
      username: "inactive-user",
      password: password,
      status: "suspended"
    )
    cases = [
      [ "missing-brand", { brand_id: SecureRandom.uuid, username: user.username, password: },
        "brand_not_found", "Mã thương hiệu không tồn tại hoặc đã ngừng hoạt động." ],
      [ "inactive-brand", { brand_id: inactive_brand.slug, username: user.username, password: },
        "brand_inactive", "Mã thương hiệu không tồn tại hoặc đã ngừng hoạt động." ],
      [ "missing-account", { brand_id: brand.id, username: "unknown-account", password: },
        "account_not_found", "Tài khoản không tồn tại trong thương hiệu này." ],
      [ "inactive-account", { brand_id: brand.id, username: inactive_user.username, password: },
        "account_inactive", "Tài khoản đã bị khóa hoặc ngừng hoạt động." ],
      [ "wrong-password", { brand_id: brand.id, username: user.username, password: "wrong password value" },
        "invalid_password", "Mật khẩu không đúng." ]
    ]

    cases.each do |_name, credentials, code, message|
      post "/api/v1/auth/session", params: credentials, headers: origin_headers

      expect(response).to have_http_status(:unauthorized), response.body
      expect(response.parsed_body.dig("error", "code")).to eq(code)
      expect(response.parsed_body.dig("error", "message")).to eq(message)
      expect(response.body).not_to include(user.id, brand.id, "encrypted_password", "stack trace")
      expect(response.headers["Cache-Control"]).to include("no-store")
    end
  end

  it "limits repeated identifier failures without consuming the quota for valid sign-ins" do
    10.times do
      post "/api/v1/auth/session",
        params: {
          brand_id: brand.id,
          username: "unknown",
          password: "wrong password value"
        },
        headers: origin_headers

      expect(response).to have_http_status(:unauthorized)
    end

    post "/api/v1/auth/session",
      params: {
        brand_id: brand.id,
        username: "unknown",
        password: "wrong password value"
      },
      headers: origin_headers

    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")
    expect(response.parsed_body.dig("error", "message")).to include("Vui lòng chờ")
    expect(response.parsed_body.dig("error", "details", "retry_after_seconds")).to be > 0

    post "/api/v1/auth/session",
      params: {
        brand_id: brand.id,
        username: "another-unknown-account",
        password: "wrong password value"
      },
      headers: origin_headers

    expect(response).to have_http_status(:unauthorized)

    12.times do
      post "/api/v1/auth/session",
        params: {
          brand_id: brand.id,
          username: user.username,
          password: password
        },
        headers: origin_headers

      expect(response).to have_http_status(:created)
    end

    post "/api/v1/auth/session",
      params: {
        brand_id: brand.id,
        username: "unknown-on-second-ip",
        password: "wrong password value"
      },
      headers: origin_headers.merge("REMOTE_ADDR" => "203.0.113.41")

    expect(response).to have_http_status(:unauthorized)
  end

  it "limits password spraying across identifiers from one client IP" do
    100.times do |attempt|
      post "/api/v1/auth/session",
        params: {
          brand_id: brand.id,
          username: "unknown-#{attempt}",
          password: "wrong password value"
        },
        headers: origin_headers

      expect(response).to have_http_status(:unauthorized)
    end

    post "/api/v1/auth/session",
      params: {
        brand_id: brand.id,
        username: "unknown-over-limit",
        password: "wrong password value"
      },
      headers: origin_headers

    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")
  end

  it "rejects locked, suspended, and cross-Brand authentication" do
    other_brand = create(:brand_record)
    failures = [
      -> { user.update!(locked_at: Time.current) },
      -> { user.update!(locked_at: nil, status: "suspended") }
    ]

    failures.each do |prepare|
      prepare.call
      post "/api/v1/auth/session",
        params: { brand_id: brand.id, username: user.username, password: password },
        headers: origin_headers
      expect(response).to have_http_status(:unauthorized)
    end

    user.update!(status: "active")
    post "/api/v1/auth/session",
      params: {
        brand_id: other_brand.id,
        username: user.username,
        password: password
      },
      headers: origin_headers
    expect(response).to have_http_status(:unauthorized)
  end

  it "requires the approved browser origin" do
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: user.username, password: password }

    expect(response).to have_http_status(:unprocessable_content)
  end

  it "derives the current actor from the session and revokes it on CSRF-protected logout" do
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: user.username, password: password },
      headers: origin_headers
    csrf_token = response.parsed_body.dig("session", "csrf_token")
    cookie = session_cookie_from(response)

    get "/api/v1/auth/session",
      params: {
        actor_id: SecureRandom.uuid,
        brand_id: SecureRandom.uuid,
        branch_id: SecureRandom.uuid,
        role: "Owner"
      },
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to include("no-store")
    expect(response.parsed_body.dig("session", "user_id")).to eq(user.id)
    expect(response.parsed_body.dig("session", "brand_id")).to eq(brand.id)

    delete "/api/v1/auth/session", headers: origin_headers.merge("Cookie" => cookie)
    expect(response).to have_http_status(:unprocessable_content)

    delete "/api/v1/auth/session",
      headers: origin_headers.merge("Cookie" => cookie, "X-CSRF-Token" => csrf_token)
    expect(response).to have_http_status(:no_content)
    expect(response.headers["Cache-Control"]).to include("no-store")

    get "/api/v1/auth/session", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:unauthorized)
    expect(response.headers["Cache-Control"]).to include("no-store")
  end

  it "never falls back to a valid cookie when an Authorization header is present but invalid" do
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: user.username, password: password },
      headers: origin_headers
    cookie = session_cookie_from(response)

    [ "", "   ", "Basic invalid", "Bearer", "Bearer invalid", "Bearer invalid extra", "Bearer a, Bearer b" ].each do |authorization|
      get "/api/v1/auth/session",
        headers: { "Cookie" => cookie, "Authorization" => authorization }

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    end

    post "/api/v1/mobile/session",
      params: { brand_id: brand.id, username: user.username, password: password },
      headers: { "REMOTE_ADDR" => "198.51.100.78" },
      as: :json
    expired_token = response.parsed_body.dig("session", "token")
    expired_session_id = response.parsed_body.dig("session", "id")
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord
      .where(id: expired_session_id).update_all(idle_expires_at: 1.second.ago)

    get "/api/v1/auth/session",
      headers: { "Cookie" => cookie, "Authorization" => "Bearer #{expired_token}" }
    expect(response).to have_http_status(:unauthorized)
  end

  it "temporarily locks an account after the configured failed-attempt threshold" do
    Devise.maximum_attempts.times do
      post "/api/v1/auth/session",
        params: {
          brand_id: brand.id,
          username: user.username,
          password: "wrong password value"
        },
        headers: origin_headers
    end

    expect(user.reload).to be_access_locked
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: user.username, password: password },
      headers: origin_headers
    expect(response).to have_http_status(:unauthorized)
  end
end
