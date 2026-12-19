require "rails_helper"

RSpec.describe "Platform Root PIN and TOTP authentication", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:origin_headers) { { "Origin" => "http://localhost:5173" } }

  before do
    device = Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.create!(
      identity_digest: Digest::SHA256.hexdigest("pin-request-spec-managed-device"),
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
    allow(PlatformRootIdentityComposition).to receive(:managed_device_ingress).and_return(verifier)
  end

  def issue_bootstrap
    PlatformRootIdentityComposition.authentication_use_case.call(
      operation: :issue_bootstrap,
      email: "root@example.test",
      display_name: "Platform Root"
    )
  end

  def code_for(secret, at: Time.current)
    ROTP::TOTP.new(
      secret,
      issuer: Identity::Infrastructure::Adapters::PinTotpPlatformRootAuthentication::TOTP_ISSUER,
      digits: 6,
      interval: 30
    ).at(at)
  end

  def initialize_and_activate_root
    issued = issue_bootstrap
    post "/api/v1/platform/root/bootstrap/initialize",
      params: {
        token: issued.payload.fetch(:bootstrap_token),
        account_identifier: "after-four-root",
        pin: "86420975",
        pin_confirmation: "86420975"
      },
      headers: origin_headers,
      as: :json
    expect(response).to have_http_status(:created)
    initialized = response.parsed_body

    post "/api/v1/platform/root/bootstrap/confirmation",
      params: {
        token: issued.payload.fetch(:bootstrap_token),
        totp_code: code_for(initialized.fetch("manual_entry_key")),
        recovery_materials_acknowledged: true
      },
      headers: origin_headers,
      as: :json
    expect(response).to have_http_status(:created)
    initialized
  end

  it "completes one-time initialization and exposes both purpose-bound keys only in that response" do
    travel_to(Time.utc(2026, 12, 14, 10, 0, 0)) do
      initialized = initialize_and_activate_root

      expect(response.headers.fetch("Cache-Control")).to include("no-store")
      expect(initialized.dig("recovery_credentials", "pin_reset_key")).to start_with("AF-PR-")
      expect(initialized.dig("recovery_credentials", "totp_recovery_key")).to start_with("AF-TR-")

      get "/api/v1/platform/root/session", as: :json
      expect(response).to have_http_status(:unauthorized)
      persisted = Identity::Infrastructure::Persistence::PlatformRootRecoveryCredentialRecord
        .all.map(&:attributes).to_json
      expect(persisted).not_to include(initialized.dig("recovery_credentials", "pin_reset_key"))
      expect(persisted).not_to include(initialized.dig("recovery_credentials", "totp_recovery_key"))
    end
  end

  it "restarts incomplete bootstrap through an explicit no-store endpoint" do
    issued = issue_bootstrap
    token = issued.payload.fetch(:bootstrap_token)
    post "/api/v1/platform/root/bootstrap/initialize",
      params: {
        token:,
        account_identifier: "after-four-root",
        pin: "86420975",
        pin_confirmation: "86420975"
      },
      headers: origin_headers,
      as: :json
    expect(response).to have_http_status(:created)

    post "/api/v1/platform/root/bootstrap/restart",
      params: { token: }, headers: origin_headers, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.headers.fetch("Cache-Control")).to include("no-store")

    post "/api/v1/platform/root/bootstrap/initialize",
      params: {
        token:,
        account_identifier: "after-four-root",
        pin: "97531086",
        pin_confirmation: "97531086"
      },
      headers: origin_headers,
      as: :json
    expect(response).to have_http_status(:created)
  end

  it "requires an authenticated Root context for migration restart" do
    post "/api/v1/platform/root/migration/restart",
      params: {}, headers: origin_headers, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it "creates an opaque Root session only with Account, PIN, and a fresh TOTP" do
    travel_to(Time.utc(2026, 12, 14, 10, 0, 0)) do
      initialized = initialize_and_activate_root
      travel 30.seconds

      post "/api/v1/platform/root/authentication/verification",
        params: {
          account_identifier: "after-four-root",
          pin: "86420975",
          totp_code: code_for(initialized.fetch("manual_entry_key"))
        },
        headers: origin_headers,
        as: :json

      expect(response).to have_http_status(:created)
      expect(response.parsed_body.dig("session", "csrf_token")).to be_present
      get "/api/v1/platform/root/session", as: :json
      expect(response).to have_http_status(:ok)
    end
  end

  it "keeps PIN reset and authenticator recovery on distinct endpoints and credentials" do
    travel_to(Time.utc(2026, 12, 14, 10, 0, 0)) do
      initialized = initialize_and_activate_root
      pin_reset_key = initialized.dig("recovery_credentials", "pin_reset_key")
      totp_recovery_key = initialized.dig("recovery_credentials", "totp_recovery_key")

      post "/api/v1/platform/root/recovery/pin-reset",
        params: {
          account_identifier: "after-four-root",
          pin_reset_key: totp_recovery_key
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:unauthorized)

      post "/api/v1/platform/root/recovery/totp",
        params: {
          account_identifier: "after-four-root",
          totp_recovery_key: pin_reset_key
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:unauthorized)

      post "/api/v1/platform/root/recovery/pin-reset",
        params: {
          account_identifier: "after-four-root",
          pin_reset_key: pin_reset_key
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:created)
      ceremony = response.parsed_body

      post "/api/v1/platform/root/recovery/pin-reset/confirmation",
        params: {
          ceremony_id: ceremony.fetch("ceremony_id"),
          ceremony_token: ceremony.fetch("ceremony_token"),
          new_pin: "97531086",
          new_pin_confirmation: "97531086"
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:ok)
    end
  end

  it "recovers TOTP through the persistent key without changing PIN and rejects replay and expiry" do
    travel_to(Time.utc(2026, 12, 14, 10, 0, 0)) do
      initialized = initialize_and_activate_root
      original_secret = initialized.fetch("manual_entry_key")
      recovery_key = initialized.dig("recovery_credentials", "totp_recovery_key")
      travel 30.seconds

      post "/api/v1/platform/root/authentication/verification",
        params: {
          account_identifier: "after-four-root",
          pin: "86420975",
          totp_code: code_for(original_secret)
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:created)

      post "/api/v1/platform/root/recovery/totp",
        params: {
          account_identifier: "after-four-root",
          totp_recovery_key: recovery_key
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:created)
      ceremony = response.parsed_body
      replacement_secret = ceremony.fetch("manual_entry_key")
      confirmation = {
        ceremony_id: ceremony.fetch("ceremony_id"),
        ceremony_token: ceremony.fetch("ceremony_token"),
        totp_code: code_for(replacement_secret)
      }

      post "/api/v1/platform/root/recovery/totp/confirmation",
        params: confirmation, headers: origin_headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("sessions_revoked" => true)
      expect(Platform::Administration::Infrastructure::Persistence::EventRecord.where(
        action: "platform.root.totp_recovery.completed"
      ).count).to eq(1)

      get "/api/v1/platform/root/session", as: :json
      expect(response).to have_http_status(:unauthorized)

      post "/api/v1/platform/root/recovery/totp/confirmation",
        params: confirmation, headers: origin_headers, as: :json
      expect(response).to have_http_status(:unauthorized)
      expect(Platform::Administration::Infrastructure::Persistence::EventRecord.where(
        action: "platform.root.totp_recovery.completed"
      ).count).to eq(1)

      travel 30.seconds
      post "/api/v1/platform/root/authentication/verification",
        params: {
          account_identifier: "after-four-root",
          pin: "86420975",
          totp_code: code_for(original_secret)
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:unauthorized)

      post "/api/v1/platform/root/authentication/verification",
        params: {
          account_identifier: "after-four-root",
          pin: "86420975",
          totp_code: code_for(replacement_secret)
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:created)

      post "/api/v1/platform/root/recovery/totp",
        params: {
          account_identifier: "after-four-root",
          totp_recovery_key: recovery_key
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:created)
      expiring_ceremony = response.parsed_body
      travel_to(Time.iso8601(expiring_ceremony.fetch("expires_at")) + 1.second)

      post "/api/v1/platform/root/recovery/totp/confirmation",
        params: {
          ceremony_id: expiring_ceremony.fetch("ceremony_id"),
          ceremony_token: expiring_ceremony.fetch("ceremony_token"),
          totp_code: code_for(expiring_ceremony.fetch("manual_entry_key"))
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:unauthorized)
    end
  end

  it "removes legacy WebAuthn login once the target policy is active" do
    travel_to(Time.utc(2026, 12, 14, 10, 0, 0)) do
      initialize_and_activate_root

      post "/api/v1/platform/root/migration/webauthn/authentication/options",
        params: {},
        headers: origin_headers,
        as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers.fetch("Cache-Control")).to include("no-store")
    end
  end
end
