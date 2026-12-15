require "rails_helper"

RSpec.describe "Platform Administration authentication boundaries", type: :request do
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
    Rails.configuration.x.platform_auth.private_proxy_networks = [ IPAddr.new("172.28.3.0/24") ]

    get "/api/v1/platform/root/session", as: :json
    expect(response).to have_http_status(:not_found)

    get "/api/v1/platform/root/session",
      headers: { "X-After-Four-Ingress-Plane" => "public" },
      as: :json
    expect(response).to have_http_status(:not_found)

    get "/api/v1/platform/root/session",
      headers: {
        "X-After-Four-Ingress-Plane" => "private-root",
        "REMOTE_ADDR" => "172.28.0.10"
      },
      as: :json
    expect(response).to have_http_status(:not_found)

    get "/api/v1/platform/root/session",
      headers: {
        "X-After-Four-Ingress-Plane" => "private-root",
        "REMOTE_ADDR" => "172.28.3.10"
      },
      as: :json
    expect(response).to have_http_status(:unauthorized)
  ensure
    Rails.configuration.x.platform_auth.private_proxy_networks = original_networks
  end

  it "rejects unauthenticated Root commands before accepting target input" do
    post "/api/v1/platform/administration/brands",
      params: { name: "Unauthorized Brand", slug: "unauthorized-brand",
                organization_name: "Unauthorized Organization" },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    expect(Organization::Infrastructure::Persistence::BrandRecord
      .where(slug: "unauthorized-brand")).to be_empty
  end

  it "keeps Owner invitation token reissue behind Root authentication" do
    invitation_id = SecureRandom.uuid
    post "/api/v1/platform/administration/owner-invitations/#{invitation_id}/token-reissue",
      params: {
        brand_id: SecureRandom.uuid,
        owner_identity_id: SecureRandom.uuid,
        reason: "Original token unavailable"
      },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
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
    get "/api/v1/owner/administration/dashboard", as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    expect(response.headers.fetch("Cache-Control")).to include("no-store")
  end

  it "does not treat a valid Platform Root session as Brand business-data authority" do
    root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "root-business-boundary@example.test",
      display_name: "Root business boundary",
      webauthn_user_handle: WebAuthn.generate_user_id,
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

  it "limits Root step-up options per authenticated session" do
    root, credential = create_active_root_authentication_fixture
    first_session = create_root_session_evidence(root:, credential:)
    second_session = create_root_session_evidence(root:, credential:)

    10.times do
      post "/api/v1/platform/root/step-up/options",
        params: { action_code: "platform.owner.invite" },
        headers: root_step_up_headers(first_session, ip: "198.51.100.70"),
        as: :json

      expect(response).to have_http_status(:ok)
    end

    post "/api/v1/platform/root/step-up/options",
      params: { action_code: "platform.owner.invite" },
      headers: root_step_up_headers(first_session, ip: "198.51.100.70"),
      as: :json

    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")

    post "/api/v1/platform/root/step-up/options",
      params: { action_code: "platform.owner.invite" },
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
          params: { action_code: "platform.owner.invite" },
          headers: root_step_up_headers(session_evidence, ip: "198.51.100.71"),
          as: :json

        expect(response).to have_http_status(:ok)
      end
    end

    post "/api/v1/platform/root/step-up/options",
      params: { action_code: "platform.owner.invite" },
      headers: root_step_up_headers(sessions.last, ip: "198.51.100.71"),
      as: :json

    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")
  end

  it "returns a specific fail-closed API outcome when final-Owner continuity would be lost" do
    context = Object.new
    authentication = double("Owner authentication")
    administration = double("Owner administration")
    allow(authentication).to receive(:call).and_return(
      Identity::Application::Contracts::PrivilegedAuthenticationResult.success(context:)
    )
    allow(administration).to receive(:call).and_return(
      Identity::Application::OwnerAdministrationResult.failure(
        "final_owner_continuity_required"
      )
    )
    allow(OwnerIdentityComposition).to receive(:authentication_use_case).and_return(authentication)
    allow(OwnerAdministrationComposition).to receive(:use_case).and_return(administration)

    post "/api/v1/owner/administration/governance-proposals",
      params: {
        brand_id: SecureRandom.uuid,
        action_code: "depart",
        target_membership_id: SecureRandom.uuid,
        reason: "Voluntary departure"
      },
      headers: {
        "Origin" => "http://localhost:5173",
        "X-Owner-CSRF-Token" => "test-csrf"
      },
      as: :json

    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code"))
      .to eq("final_owner_continuity_required")
    expect(response.parsed_body.dig("error", "message"))
      .to eq("Owner cuối cùng đang hoạt động không thể rời Brand. Hãy bổ nhiệm và kích hoạt một Owner khác trước.")
  end


  def create_active_root_authentication_fixture
    root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "root-step-up-rate-limit@example.test",
      display_name: "Root step-up rate limit",
      webauthn_user_handle: WebAuthn.generate_user_id,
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
