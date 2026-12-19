require "rails_helper"

RSpec.describe "Platform Administration authentication boundaries", type: :request do
  PLATFORM_COLLECTION_QUERY_ENDPOINTS = {
    overview: "/api/v1/platform/administration/overview",
    list_brands: "/api/v1/platform/administration/brands",
    list_owners: "/api/v1/platform/administration/owners",
    list_accounts: "/api/v1/platform/administration/accounts",
    security_center: "/api/v1/platform/administration/security",
    list_audit_events: "/api/v1/platform/administration/audit-events",
    list_support_grants: "/api/v1/platform/administration/support-access",
    settings: "/api/v1/platform/administration/settings",
    operations: "/api/v1/platform/administration/operations"
  }.freeze

  before do
    device = Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.create!(
      identity_digest: Digest::SHA256.hexdigest("administration-request-spec-managed-device"),
      label: "Thiết bị kiểm thử Root",
      platform: "macos",
      status: "active",
      registered_at: Time.current - 1.hour,
      approved_at: Time.current - 30.minutes,
      registered_by_platform_root_identity_id: SecureRandom.uuid,
      approved_by_platform_root_identity_id: SecureRandom.uuid,
      approval_reason: "Disposable test enrollment"
    )
    context = Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress::DeviceContext.new(
      id: device.id.to_s, label: device.label, platform: device.platform
    )
    verifier = instance_double(
      Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress,
      enforced?: true,
      verify: context
    )
    allow(PlatformRootIdentityComposition).to receive(:managed_device_ingress).and_wrap_original do |original|
      Rails.env.production? ? original.call : verifier
    end
  end

  it "hydrates legacy bootstrap progress only through the migration namespace" do
    issued = legacy_platform_root_authentication.call(
      operation: :issue_bootstrap,
      input: {
        email: "bootstrap-status@example.test",
        display_name: "Bootstrap status"
      }
    )
    root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.find(
      issued.payload.fetch(:root_identity_id)
    )
    4.times do |index|
      Identity::Infrastructure::Persistence::PlatformRootWebauthnCredentialRecord.create!(
        platform_root_identity_id: root.id,
        credential_id: "bootstrap-status-credential-#{index}",
        public_key: "test-public-key-#{index}",
        sign_count: 0,
        nickname: "Existing factor #{index + 1}",
        authenticator_attachment: index == 3 ? "cross-platform" : "platform",
        transports: [],
        backup_eligible: index != 2,
        backed_up: index != 2
      )
    end

    expect do
      post "/api/v1/platform/root/migration/webauthn/bootstrap/status",
        params: { token: issued.payload.fetch(:bootstrap_token) },
        headers: { "Origin" => "http://localhost:5173" },
        as: :json
    end.not_to change(Identity::Infrastructure::Persistence::PlatformRootWebauthnCeremonyRecord, :count)

    expect(response).to have_http_status(:ok)
    expect(response.headers.fetch("Cache-Control")).to include("no-store")
    expect(response.parsed_body).to include(
      "root_status" => "pending_bootstrap",
      "factor_count" => 4,
      "next_factor_ordinal" => 5,
      "policy_satisfied" => false,
      "policy_version" => "root-webauthn-v1",
      "existing_credential_assertion_available" => false
    )
  end

  it "keeps migration-only existing-credential bootstrap assertion token-gated" do
    post "/api/v1/platform/root/migration/webauthn/bootstrap/existing-credential/options",
      params: { token: "invalid" },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:unauthorized)

    post "/api/v1/platform/root/migration/webauthn/bootstrap/existing-credential/verification",
      params: {
        token: "invalid",
        ceremony_id: SecureRandom.uuid,
        credential: { id: "invalid", type: "public-key", response: {} }
      },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects invalid migration bootstrap status evidence without exposing Root state" do
    post "/api/v1/platform/root/migration/webauthn/bootstrap/status",
      params: { token: "invalid" },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.headers.fetch("Cache-Control")).to include("no-store")
    expect(response.parsed_body).to include(
      "error" => {
        "code" => "authentication_required",
        "message" => "Bạn cần đăng nhập để tiếp tục.",
        "retryable" => false,
        "request_id" => response.request.request_id,
        "details" => {},
        "field_errors" => []
      }
    )
  end

  it "keeps ordinary factor management unavailable before Root activation" do
    post "/api/v1/platform/root/migration/webauthn/factors/options",
      params: {},
      headers: { "Origin" => "http://localhost:5173" },
      as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
  end

  it "rejects unauthenticated Root reads without caching the response" do
    get "/api/v1/platform/administration/overview", as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    expect(response.headers.fetch("Cache-Control")).to include("no-store")
  end

  it "fails closed for Platform Root APIs outside the private ingress plane in production" do
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production"))
    original_networks = Rails.configuration.x.platform_auth.private_proxy_networks
    original_enforced = Rails.configuration.x.platform_auth.managed_device_enforced
    original_signing_key = Rails.configuration.x.platform_auth.device_ingress_signing_key
    Rails.configuration.x.platform_auth.private_proxy_networks = [ IPAddr.new("172.28.3.0/24") ]
    Rails.configuration.x.platform_auth.managed_device_enforced = true
    Rails.configuration.x.platform_auth.device_ingress_signing_key = "p" * 32

    get "/api/v1/platform/root/session", as: :json
    expect(response).to have_http_status(:not_found)

    get "/api/v1/platform/root/session",
      headers: { "X-After-Four-Ingress-Plane" => "public" },
      as: :json
    expect(response).to have_http_status(:not_found)

    get "/api/v1/platform/root/session",
      headers: {
        "X-After-Four-Ingress-Plane" => "private-root",
        "REMOTE_ADDR" => "172.28.0.10",
        "X-Forwarded-For" => "172.28.3.10"
      },
      as: :json
    expect(response).to have_http_status(:not_found)

    get "/api/v1/platform/root/session",
      headers: {
        "X-After-Four-Ingress-Plane" => "private-root",
        "REMOTE_ADDR" => "172.28.3.10"
      },
      as: :json
    expect(response).to have_http_status(:not_found)

    get "/health/live",
      headers: {
        "X-After-Four-Ingress-Plane" => "public",
        "REMOTE_ADDR" => "172.28.0.10"
      },
      as: :json
    expect(response).to have_http_status(:ok)
  ensure
    Rails.configuration.x.platform_auth.private_proxy_networks = original_networks
    Rails.configuration.x.platform_auth.managed_device_enforced = original_enforced
    Rails.configuration.x.platform_auth.device_ingress_signing_key = original_signing_key
  end

  it "rejects unauthenticated Root commands before accepting target input" do
    post "/api/v1/platform/administration/brands",
      params: { name: "Unauthorized Brand", slug: "unauthorized-brand",
                brand_name: "Unauthorized Brand" },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    expect(BrandManagement::Infrastructure::Persistence::BrandRecord
      .where(slug: "unauthorized-brand")).to be_empty
  end

  it "does not expose a public Root registration route" do
    post "/api/v1/platform/root/registration", params: {}, as: :json

    expect(response).to have_http_status(:not_found)
  end

  it "keeps migration-only recovery enrollment token-gated and exact-origin constrained" do
    post "/api/v1/platform/root/migration/webauthn/recovery/options",
      params: { token: "invalid" },
      headers: { "Origin" => "https://attacker.example" },
      as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")

    post "/api/v1/platform/root/migration/webauthn/recovery/options",
      params: { token: "invalid" },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it "uses the private Platform Root origin instead of the public business origin" do
    original_origin = Rails.configuration.x.platform_auth.browser_origin
    Rails.configuration.x.platform_auth.browser_origin = "https://root.after-four.internal"

    post "/api/v1/platform/root/migration/webauthn/recovery/options",
      params: { token: "invalid" },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")

    post "/api/v1/platform/root/migration/webauthn/recovery/options",
      params: { token: "invalid" },
      headers: { "Origin" => "https://root.after-four.internal" },
      as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
  ensure
    Rails.configuration.x.platform_auth.browser_origin = original_origin
  end

  it "builds migration-only Platform Root ceremonies with the private relying party" do
    original_origin = Rails.configuration.x.platform_auth.browser_origin
    original_relying_party = Rails.configuration.x.platform_auth.webauthn_relying_party
    Rails.configuration.x.platform_auth.browser_origin = "https://root.private.test"
    Rails.configuration.x.platform_auth.webauthn_relying_party = WebAuthn::RelyingParty.new(
      allowed_origins: [ "https://root.private.test" ],
      allowed_top_origins: [],
      verify_cross_origin: true,
      id: "root.private.test",
      name: "AFTER FOUR Platform Administration",
      encoding: :base64url
    )
    issued = legacy_platform_root_authentication.call(
      operation: :issue_bootstrap,
      input: {
        email: "private-relying-party@example.test",
        display_name: "Private relying party"
      }
    )

    post "/api/v1/platform/root/migration/webauthn/bootstrap/options",
      params: { token: issued.payload.fetch(:bootstrap_token) },
      headers: { "Origin" => "https://root.private.test" },
      as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("public_key", "rp", "id")).to eq("root.private.test")
  ensure
    Rails.configuration.x.platform_auth.browser_origin = original_origin
    Rails.configuration.x.platform_auth.webauthn_relying_party = original_relying_party
  end

  it "keeps recovery material rotation behind an authenticated Root session" do
    post "/api/v1/platform/root/migration/webauthn/recovery-materials/rotation",
      params: { reason: "Custodian handover" },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it "isolates every notification inbox behind its own authenticated identity boundary" do
    get "/api/v1/platform/notifications", as: :json
    expect(response).to have_http_status(:unauthorized)

    get "/api/v1/owner/notifications", as: :json
    expect(response).to have_http_status(:unauthorized)

    get "/api/v1/workforce/notifications", as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects unsigned provider webhooks without caching the response" do
    post "/api/v1/webhooks/resend",
      params: { type: "email.delivered", data: { email_id: "forged" } }.to_json,
      headers: { "Content-Type" => "application/json" }

    expect(response).to have_http_status(:unauthorized)
    expect(response.headers.fetch("Cache-Control")).to include("no-store")
  end

  it "rejects unauthenticated Root factor revocation" do
    delete "/api/v1/platform/root/migration/webauthn/factors/#{SecureRandom.uuid}",
      params: { reason: "Unauthorized" },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
  end

  it "rejects unauthenticated Owner administration independently of Root" do
    get "/api/v1/owner/dashboard", as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    expect(response.headers.fetch("Cache-Control")).to include("no-store")
  end

  it "does not treat a valid Platform Root session as Brand business-data authority" do
    root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "root-business-boundary@example.test",
      display_name: "Root business boundary",
      webauthn_user_handle: SecureRandom.urlsafe_base64(32),
      status: "active",
      activated_at: Time.current
    )
    credential = Identity::Infrastructure::Persistence::PlatformRootWebauthnCredentialRecord.create!(
      platform_root_identity_id: root.id,
      credential_id: "root-business-boundary-#{SecureRandom.hex(12)}",
      public_key: "test-public-key",
      sign_count: 0,
      nickname: "Boundary credential",
      transports: [],
      backup_eligible: false,
      backed_up: false
    )
    secret = SecureRandom.urlsafe_base64(32)
    session = Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord.create!(
      platform_root_identity_id: root.id,
      platform_root_managed_device_id: current_platform_managed_device_id,
      authenticated_credential_id: credential.id,
      secret_verifier_digest: Digest::SHA256.hexdigest(secret),
      csrf_verifier_digest: Digest::SHA256.hexdigest("csrf"),
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 15.minutes.from_now,
      absolute_expires_at: 8.hours.from_now,
      security_version: root.security_version
    )
    cookie = "after_four_platform_root=#{session.id}.#{secret}"

    get "/api/v1/platform/root/session", headers: { "Cookie" => cookie }, as: :json
    expect(response).to have_http_status(:ok)

    get "/api/v1/branches/#{SecureRandom.uuid}/orders/#{SecureRandom.uuid}",
      headers: { "Cookie" => cookie },
      as: :json
    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
  end

  PLATFORM_COLLECTION_QUERY_ENDPOINTS.each do |operation, path|
    it "executes the real Root query scope for #{operation}" do
      create(:brand_record, name: "Root query Brand A", slug: "root-query-a")
      create(:brand_record, name: "Root query Brand B", slug: "root-query-b")
      root, credential = create_active_root_authentication_fixture
      session = create_root_session_evidence(root:, credential:)

      get path, headers: root_step_up_headers(session, ip: "198.51.100.72"), as: :json

      expect(response).to have_http_status(:ok), response.body
      expect(response.parsed_body).to have_key("data")
      expect(response.headers.fetch("Cache-Control")).to include("no-store")
    end
  end

  it "reads only Platform Root notifications through the Root recipient scope" do
    notification_record = Platform::Notifications::Infrastructure::Persistence::NotificationRecord
    notification_record.create!(
      recipient_kind: "platform_root",
      recipient_reference: "platform-root",
      source_event_key: "m1-platform-root-notification",
      event_type: "platform.root.audit",
      category: "security",
      severity: "important",
      title: "Root notification",
      body: "Root-only notification evidence",
      occurred_at: Time.current
    )
    notification_record.create!(
      recipient_kind: "owner",
      recipient_reference: SecureRandom.uuid,
      source_event_key: "m1-platform-foreign-notification",
      event_type: "owner.audit",
      category: "security",
      severity: "important",
      title: "Foreign notification",
      body: "Foreign notification evidence",
      occurred_at: Time.current
    )
    root, credential = create_active_root_authentication_fixture
    session = create_root_session_evidence(root:, credential:)

    get "/api/v1/platform/notifications",
      headers: root_step_up_headers(session, ip: "198.51.100.73"),
      as: :json

    expect(response).to have_http_status(:ok), response.body
    notifications = response.parsed_body.dig("data", "notifications")
    expect(notifications.map { |item| item.fetch("event_type") }).to include("platform.root.audit")
    expect(notifications.map { |item| item.fetch("event_type") }).not_to include("owner.audit")
  end

  it "limits Root step-up options per authenticated session" do
    root, credential = create_active_root_authentication_fixture
    first_session = create_root_session_evidence(root:, credential:)
    second_session = create_root_session_evidence(root:, credential:)

    10.times do
      post "/api/v1/platform/root/step-up/options",
        params: { action_code: "platform.owner.create" },
        headers: root_step_up_headers(first_session, ip: "198.51.100.70"),
        as: :json

      expect(response).to have_http_status(:ok)
    end

    post "/api/v1/platform/root/step-up/options",
      params: { action_code: "platform.owner.create" },
      headers: root_step_up_headers(first_session, ip: "198.51.100.70"),
      as: :json

    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")

    post "/api/v1/platform/root/step-up/options",
      params: { action_code: "platform.owner.create" },
      headers: root_step_up_headers(second_session, ip: "198.51.100.70"),
      as: :json

    expect(response).to have_http_status(:ok)
  end

  it "caps aggregate Root step-up traffic from one client IP across sessions" do
    root, credential = create_active_root_authentication_fixture
    sessions = 4.times.map { create_root_session_evidence(root:, credential:) }

    sessions.first(3).each do |session_evidence|
      10.times do
        post "/api/v1/platform/root/step-up/options",
          params: { action_code: "platform.owner.create" },
          headers: root_step_up_headers(session_evidence, ip: "198.51.100.71"),
          as: :json

        expect(response).to have_http_status(:ok)
      end
    end

    post "/api/v1/platform/root/step-up/options",
      params: { action_code: "platform.owner.create" },
      headers: root_step_up_headers(sessions.last, ip: "198.51.100.71"),
      as: :json

    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")
  end

  def create_active_root_authentication_fixture
    root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "root-step-up-rate-limit@example.test",
      display_name: "Root step-up rate limit",
      webauthn_user_handle: SecureRandom.urlsafe_base64(32),
      status: "active",
      activated_at: Time.current
    )
    credential = Identity::Infrastructure::Persistence::PlatformRootWebauthnCredentialRecord.create!(
      platform_root_identity_id: root.id,
      credential_id: "root-step-up-rate-limit-#{SecureRandom.hex(12)}",
      public_key: "test-public-key",
      sign_count: 0,
      nickname: "Step-up credential",
      transports: [],
      backup_eligible: false,
      backed_up: false
    )
    [ root, credential ]
  end

  def create_root_session_evidence(root:, credential:)
    secret = SecureRandom.urlsafe_base64(32)
    csrf = SecureRandom.urlsafe_base64(32)
    session = Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord.create!(
      platform_root_identity_id: root.id,
      platform_root_managed_device_id: current_platform_managed_device_id,
      authenticated_credential_id: credential.id,
      secret_verifier_digest: Digest::SHA256.hexdigest(secret),
      csrf_verifier_digest: Digest::SHA256.hexdigest(csrf),
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 15.minutes.from_now,
      absolute_expires_at: 8.hours.from_now,
      security_version: root.security_version
    )
    { session:, secret:, csrf: }
  end

  def current_platform_managed_device_id
    Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.order(:created_at).last.id
  end

  def root_step_up_headers(evidence, ip:)
    {
      "Origin" => "http://localhost:5173",
      "Cookie" => "after_four_platform_root=#{evidence.fetch(:session).id}.#{evidence.fetch(:secret)}",
      "X-Platform-CSRF-Token" => evidence.fetch(:csrf),
      "REMOTE_ADDR" => ip
    }
  end

  def legacy_platform_root_authentication
    Identity::Infrastructure::Adapters::WebauthnPlatformRootAuthentication.new(
      audit_log: PlatformAdministrationAuditLog.new,
      factor_policy: Rails.configuration.x.platform_auth.root_factor_policy,
      relying_party: Rails.configuration.x.platform_auth.webauthn_relying_party
    )
  end
end
