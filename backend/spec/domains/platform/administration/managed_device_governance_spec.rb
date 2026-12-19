require "rails_helper"

RSpec.describe Platform::Administration::Application::Workflows::ManagedDeviceGovernance,
  type: :model do
  let(:root) do
    Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "managed-device-governance@example.test",
      display_name: "Platform Root",
      account_identifier: "managed-device-root",
      webauthn_user_handle: SecureRandom.urlsafe_base64(32),
      status: "active",
      activated_at: Time.current
    )
  end
  let(:store) do
    Identity::Infrastructure::Adapters::ActiveRecordManagedDeviceGovernanceStore.new
  end
  let(:workflow) do
    described_class.new(
      store:,
      audit_trail: PlatformAdministrationPersistenceComposition.audit_trail,
      transaction_boundary: PlatformAdministrationPersistenceComposition.transaction_boundary
    )
  end
  let(:registration_context) { Struct.new(:root_identity_id, :session_id).new(root.id, SecureRandom.uuid) }
  let(:approval_context) { Struct.new(:root_identity_id, :session_id).new(root.id, SecureRandom.uuid) }

  it "requires a distinct approval session and records immutable provenance" do
    pending_device = workflow.register(
      context: registration_context,
      identity: "managed-device-governance-test-device",
      label: "Thiết bị kiểm thử quản trị",
      platform: "macos"
    )
    record = Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.find(pending_device.fetch(:id))
    expect(record.status).to eq("pending")

    approved = workflow.approve(
      context: approval_context,
      id: record.id,
      reason: "Đã đối chiếu thiết bị với hồ sơ PKI"
    )
    expect(approved).to include(status: "active", approval_reason: "Đã đối chiếu thiết bị với hồ sơ PKI")
    expect(record.reload).to have_attributes(
      registered_by_platform_root_identity_id: root.id,
      approved_by_platform_root_identity_id: root.id,
      registered_by_platform_root_session_id: registration_context.session_id,
      approved_by_platform_root_session_id: approval_context.session_id
    )
    expect(Platform::Administration::Infrastructure::Persistence::EventRecord
      .where(target_id: record.id).pluck(:action, :outcome)).to contain_exactly(
        [ "platform.root.managed_device.registered", "requested" ],
        [ "platform.root.managed_device.approved", "approved" ]
      )
  end

  it "rejects self-approval from the same Root session" do
    pending_device = workflow.register(
      context: registration_context,
      identity: "managed-device-governance-self-approval",
      label: "Thiết bị kiểm thử",
      platform: "other_managed"
    )

    expect do
      workflow.approve(
        context: registration_context,
        id: pending_device.fetch(:id),
        reason: "Không được tự phê duyệt"
      )
    end.to raise_error(Platform::Administration::Application::Errors::InvalidInput)
  end

  it "rejects enrollment by a suspended Root identity" do
    suspended_root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "suspended-managed-device-governance@example.test",
      display_name: "Suspended Root",
      account_identifier: "suspended-managed-device-root",
      webauthn_user_handle: SecureRandom.urlsafe_base64(32),
      status: "suspended",
      activated_at: Time.current
    )

    expect do
      workflow.register(
        context: Struct.new(:root_identity_id, :session_id).new(suspended_root.id, SecureRandom.uuid),
        identity: "managed-device-governance-unauthorized",
        label: "Thiết bị không được phép",
        platform: "macos"
      )
    end.to raise_error(Platform::Administration::Application::Errors::InvalidInput)
  end

  it "rolls back enrollment when immutable audit recording fails" do
    failing_audit_trail = double("audit_trail")
    allow(failing_audit_trail).to receive(:append).and_raise("audit sink unavailable")
    atomic_workflow = described_class.new(
      store:, audit_trail: failing_audit_trail,
      transaction_boundary: PlatformAdministrationPersistenceComposition.transaction_boundary
    )

    expect do
      atomic_workflow.register(
        context: registration_context,
        identity: "managed-device-governance-atomicity",
        label: "Thiết bị kiểm thử giao dịch",
        platform: "other_managed"
      )
    end.to raise_error("audit sink unavailable")
    expect(Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord
      .where(identity_digest: Digest::SHA256.hexdigest("managed-device-governance-atomicity"))).to be_empty
  end

  it "revokes the device and all active sessions in one transaction" do
    pending_device = workflow.register(
      context: registration_context,
      identity: "managed-device-governance-revocation",
      label: "Thiết bị kiểm thử",
      platform: "windows_server"
    )
    workflow.approve(
      context: approval_context,
      id: pending_device.fetch(:id),
      reason: "Đã xác minh"
    )
    session = Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord.create!(
      platform_root_identity_id: root.id,
      platform_root_managed_device_id: pending_device.fetch(:id),
      authentication_method: "pin_totp",
      totp_step: 10,
      secret_verifier_digest: Digest::SHA256.hexdigest("session-secret"),
      csrf_verifier_digest: Digest::SHA256.hexdigest("session-csrf"),
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 10.minutes.from_now,
      absolute_expires_at: 8.hours.from_now,
      security_version: root.security_version
    )

    workflow.revoke(
      context: approval_context,
      id: pending_device.fetch(:id),
      reason: "Thiết bị đã bị thu hồi"
    )
    expect(session.reload.revoked_at).to be_present
    expect(session.revocation_reason).to eq("managed_device_revoked")
    expect(Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord
      .find(pending_device.fetch(:id))).to have_attributes(status: "revoked")
  end
end
