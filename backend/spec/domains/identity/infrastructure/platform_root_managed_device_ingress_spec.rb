require "rails_helper"

RSpec.describe Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress do
  Request = Struct.new(:env, :request_method, :path, keyword_init: true)
  let(:signing_key) { "managed-device-test-signing-key-32-bytes-minimum" }
  let(:device_identity) { "sha256:designated-macbook-certificate-fingerprint" }
  let(:now) { Time.utc(2026, 12, 17, 8, 0, 0) }
  let(:device) do
    Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.create!(
      identity_digest: Digest::SHA256.hexdigest(device_identity),
      label: "MacBook được chỉ định",
      platform: "macos",
      status: "active",
      registered_at: now - 1.hour,
      approved_at: now - 30.minutes,
      registered_by_platform_root_identity_id: SecureRandom.uuid,
      approved_by_platform_root_identity_id: SecureRandom.uuid,
      approval_reason: "Disposable test enrollment"
    )
  end
  let(:verifier) do
    described_class.new(
      signing_key:,
      private_proxy_networks: [ IPAddr.new("172.28.3.0/24") ],
      enforced: true,
      clock: -> { now }
    )
  end

  it "accepts one fresh private-edge proof for an approved device and rejects its replay" do
    device
    request = signed_request

    expect(verifier.verify(request)).to have_attributes(
      id: device.id.to_s, label: "MacBook được chỉ định", platform: "macos"
    )
    expect(verifier.verify(request)).to be_nil
    expect(Identity::Infrastructure::Persistence::PlatformRootDeviceProofRecord.count).to eq(1)
  end

  it "rejects missing, forged, stale, public-plane and unregistered device proofs" do
    device
    expect(verifier.verify(Request.new(env: {}, request_method: "GET", path: root_path))).to be_nil
    expect(verifier.verify(signed_request(proof: "0" * 64))).to be_nil
    expect(verifier.verify(signed_request(timestamp: now.to_i - 61))).to be_nil
    expect(verifier.verify(signed_request(timestamp: now.to_i + 1))).to be_nil
    expect(verifier.verify(signed_request(plane: "public"))).to be_nil
    expect(verifier.verify(signed_request(identity: "sha256:unregistered-device-certificate"))).to be_nil
  end

  it "bypasses proof processing safely when Root ingress is disabled without a signing key" do
    disabled_verifier = described_class.new(
      signing_key: nil,
      private_proxy_networks: [ IPAddr.new("172.28.3.0/24") ],
      enforced: false,
      clock: -> { now }
    )

    expect(disabled_verifier.verify(signed_request)).to be_nil
    expect(Identity::Infrastructure::Persistence::PlatformRootDeviceProofRecord.count).to eq(0)
  end

  it "rejects a correctly signed proof as soon as the approved device is revoked" do
    device.update!(status: "revoked", revoked_at: now, revocation_reason: "Thiết bị thất lạc")

    expect(verifier.verify(signed_request)).to be_nil
  end

  it "binds proof acceptance to the method, path and immediate private proxy" do
    device
    request = signed_request
    request.path = "/api/v1/platform/administration/brands"
    expect(verifier.verify(request)).to be_nil
    expect(verifier.verify(signed_request(peer: "172.28.4.10"))).to be_nil
  end

  it "requires the same managed device when hydrating a bound Root session" do
    root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "root-device-session@example.test",
      display_name: "Root device session",
      webauthn_user_handle: SecureRandom.urlsafe_base64(32),
      status: "active",
      activated_at: now
    )
    secret = SecureRandom.urlsafe_base64(32)
    session = Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord.create!(
      platform_root_identity_id: root.id,
      platform_root_managed_device_id: device.id,
      authentication_method: "pin_totp",
      totp_step: 10,
      secret_verifier_digest: Digest::SHA256.hexdigest(secret),
      csrf_verifier_digest: Digest::SHA256.hexdigest("csrf"),
      authenticated_at: now,
      last_seen_at: now,
      idle_expires_at: now + 15.minutes,
      absolute_expires_at: now + 8.hours,
      security_version: root.security_version
    )
    adapter = Identity::Infrastructure::Adapters::PinTotpPlatformRootAuthentication.new(
      audit_log: instance_double(PlatformAdministrationAuditLog),
      clock: -> { now },
      root_pin_pepper: "root-pin-pepper",
      pin_reset_verifier_key: "pin-reset-verifier-key",
      totp_recovery_verifier_key: "totp-recovery-verifier-key"
    )

    expect(adapter.authenticate_session(
      cookie_value: "#{session.id}.#{secret}", managed_device_id: device.id
    )).to be_success
    expect(adapter.authenticate_session(
      cookie_value: "#{session.id}.#{secret}", managed_device_id: SecureRandom.uuid
    )).not_to be_success
  end

  private

  def root_path = "/api/v1/platform/root/session"

  def signed_request(
    identity: device_identity,
    timestamp: now.to_i,
    nonce: SecureRandom.urlsafe_base64(24),
    proof: nil,
    plane: "private-root",
    peer: "172.28.3.10"
  )
    value = proof || described_class.proof(
      signing_key:,
      method: "GET",
      path: root_path,
      device_identity: identity,
      timestamp:,
      nonce:
    )
    Request.new(
      request_method: "GET",
      path: root_path,
      env: {
        "REMOTE_ADDR" => peer,
        described_class::HEADER_PLANE => plane,
        described_class::HEADER_DEVICE => identity,
        described_class::HEADER_TIMESTAMP => timestamp.to_s,
        described_class::HEADER_NONCE => nonce,
        described_class::HEADER_PROOF => value
      }
    )
  end
end
