require "rails_helper"

RSpec.describe Identity::Infrastructure::Adapters::PinTotpPlatformRootAuthentication do
  PlatformRootRecord = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord
  RootRecoveryCredentialRecord =
    Identity::Infrastructure::Persistence::PlatformRootRecoveryCredentialRecord
  RootSessionRecord = Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord
  PinManagedDeviceRecord = Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord

  before do
    @now = Time.utc(2026, 12, 14, 10, 0, 0)
    @managed_device = PinManagedDeviceRecord.create!(
      identity_digest: Digest::SHA256.hexdigest("pin-spec-managed-device"),
      label: "Thiết bị kiểm thử Root",
      platform: "macos",
      status: "active",
      registered_at: @now - 1.hour,
      approved_at: @now - 30.minutes,
      registered_by_platform_root_identity_id: SecureRandom.uuid,
      approved_by_platform_root_identity_id: SecureRandom.uuid,
      approval_reason: "Disposable test enrollment"
    )
    @adapter = described_class.new(
      audit_log: PlatformAdministrationAuditLog.new,
      clock: -> { @now }
    )
  end

  def call(operation, **input)
    if %i[authentication_verify authenticate_session].include?(operation)
      input[:managed_device_id] ||= @managed_device.id
    end
    @adapter.call(operation:, input:)
  end

  def issue_bootstrap
    call(
      :issue_bootstrap,
      email: "root@example.test",
      display_name: "Platform Root"
    )
  end

  def initialize_root
    issued = issue_bootstrap
    expect(issued).to be_success
    initialized = call(
      :bootstrap_initialize,
      token: issued.payload.fetch(:bootstrap_token),
      account_identifier: "after-four-root",
      pin: "86420975",
      pin_confirmation: "86420975"
    )
    expect(initialized).to be_success
    [ issued, initialized ]
  end

  def totp(secret, at: @now)
    ROTP::TOTP.new(
      secret,
      issuer: described_class::TOTP_ISSUER,
      digits: described_class::TOTP_DIGITS,
      interval: described_class::TOTP_INTERVAL
    ).at(at)
  end

  def activate_root
    issued, initialized = initialize_root
    confirmed = call(
      :bootstrap_confirm,
      token: issued.payload.fetch(:bootstrap_token),
      totp_code: totp(initialized.payload.fetch(:manual_entry_key)),
      recovery_materials_acknowledged: true
    )
    expect(confirmed).to be_success
    [ issued, initialized ]
  end

  it "fails closed when Platform Root authentication secrets are unavailable" do
    expect do
      described_class.new(
        audit_log: PlatformAdministrationAuditLog.new,
        root_pin_pepper: nil,
        pin_reset_verifier_key: "pin-reset-key",
        totp_recovery_verifier_key: "totp-recovery-key"
      )
    end.to raise_error(ArgumentError, "Platform Root authentication secrets are unavailable")
  end

  it "enforces the singleton while issuing only a short-lived bootstrap grant" do
    first = issue_bootstrap
    second = issue_bootstrap

    expect(first).to be_success
    expect(second).not_to be_success
    expect(PlatformRootRecord.count).to eq(1)
    expect(PlatformRootRecord.first).to have_attributes(
      singleton_key: 1,
      status: "pending_bootstrap",
      pin_digest: nil,
      totp_secret: nil
    )
  end

  it "rolls back bootstrap issuance when its required audit event cannot be persisted" do
    failing_audit_log = Object.new
    def failing_audit_log.append!(**)
      raise ActiveRecord::StatementInvalid, "audit write failed"
    end
    failing_adapter = described_class.new(
      audit_log: failing_audit_log,
      clock: -> { @now }
    )

    failed = failing_adapter.call(
      operation: :issue_bootstrap,
      input: { email: "root@example.test", display_name: "Platform Root" }
    )

    expect(failed).not_to be_success
    expect(PlatformRootRecord.count).to eq(0)
    expect(issue_bootstrap).to be_success
  end

  it "rejects weak PINs before creating recovery credentials or a TOTP seed" do
    issued = issue_bootstrap

    %w[12345678 11111111 87654321 00000000].each do |weak_pin|
      result = call(
        :bootstrap_initialize,
        token: issued.payload.fetch(:bootstrap_token),
        account_identifier: "after-four-root",
        pin: weak_pin,
        pin_confirmation: weak_pin
      )
      expect(result).not_to be_success
    end

    expect(RootRecoveryCredentialRecord.count).to eq(0)
    expect(PlatformRootRecord.first).to have_attributes(pin_digest: nil, pending_totp_secret: nil)
  end

  it "creates two independent purpose-bound persistent recovery credentials and one TOTP enrollment" do
    _issued, initialized = initialize_root
    materials = initialized.payload.fetch(:recovery_credentials)

    expect(materials.keys).to contain_exactly(:pin_reset_key, :totp_recovery_key)
    expect(materials.values.uniq.length).to eq(2)
    expect(materials.fetch(:pin_reset_key)).to start_with("AF-PR-")
    expect(materials.fetch(:totp_recovery_key)).to start_with("AF-TR-")
    expect(initialized.payload.fetch(:provisioning_uri)).to start_with("otpauth://totp/")
    expect(initialized.payload.fetch(:qr_code_data_url)).to start_with("data:image/svg+xml;base64,")

    expect(RootRecoveryCredentialRecord.where(status: "active").pluck(:purpose))
      .to contain_exactly("pin_reset", "totp_recovery")
    serialized = RootRecoveryCredentialRecord.all.map(&:attributes).to_json
    expect(materials.values).to all(satisfy { |value| !serialized.include?(value) })
  end

  it "activates only after recovery acknowledgement and a valid TOTP, then rejects TOTP replay" do
    issued, initialized = initialize_root
    token = issued.payload.fetch(:bootstrap_token)
    secret = initialized.payload.fetch(:manual_entry_key)

    expect(call(
      :bootstrap_confirm,
      token:,
      totp_code: totp(secret),
      recovery_materials_acknowledged: false
    )).not_to be_success

    expect(call(
      :bootstrap_confirm,
      token:,
      totp_code: "000000",
      recovery_materials_acknowledged: true
    )).not_to be_success

    confirmed = call(
      :bootstrap_confirm,
      token:,
      totp_code: totp(secret),
      recovery_materials_acknowledged: true
    )
    replay = call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: totp(secret)
    )

    expect(confirmed).to be_success
    expect(replay).not_to be_success
    expect(PlatformRootRecord.first).to have_attributes(
      status: "active",
      pending_totp_secret: nil,
      authentication_policy_version: described_class::POLICY_VERSION
    )
  end

  it "requires Account, PIN, and a fresh TOTP for normal login and issues an opaque session" do
    _issued, initialized = activate_root
    secret = initialized.payload.fetch(:manual_entry_key)
    @now += 30.seconds

    expect(call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "00000000",
      totp_code: totp(secret)
    )).not_to be_success
    expect(call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: "000000"
    )).not_to be_success

    result = call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: totp(secret),
      client_label: "RSpec"
    )

    expect(result).to be_success
    expect(result.payload.fetch(:cookie_value)).to include(".")
    expect(result.payload.fetch(:csrf_token)).to be_present
    expect(RootSessionRecord.last).to have_attributes(
      authentication_method: "pin_totp",
      authenticated_credential_id: nil,
      client_label: "RSpec"
    )
  end

  it "fails closed for a legacy authentication caller that omits managed-device binding" do
    _issued, initialized = activate_root
    @now += 30.seconds

    result = @adapter.call(
      operation: :authentication_verify,
      input: {
        account_identifier: "after-four-root",
        pin: "86420975",
        totp_code: totp(initialized.payload.fetch(:manual_entry_key))
      }
    )

    expect(result).not_to be_success
    expect(RootSessionRecord.where(revoked_at: nil)).to be_empty
  end

  it "rejects restoration of a bound session when the legacy caller omits its device" do
    _issued, initialized = activate_root
    @now += 30.seconds
    result = call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: totp(initialized.payload.fetch(:manual_entry_key))
    )

    restored = @adapter.authenticate_session(cookie_value: result.payload.fetch(:cookie_value))

    expect(restored).not_to be_success
  end

  it "uses only the PIN Reset Key for PIN recovery, preserves TOTP, and revokes sessions" do
    _issued, initialized = activate_root
    materials = initialized.payload.fetch(:recovery_credentials)
    secret = initialized.payload.fetch(:manual_entry_key)
    @now += 30.seconds
    session = call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: totp(secret)
    )
    expect(session).to be_success

    expect(call(
      :pin_reset_start,
      account_identifier: "after-four-root",
      pin_reset_key: materials.fetch(:totp_recovery_key)
    )).not_to be_success

    started = call(
      :pin_reset_start,
      account_identifier: "after-four-root",
      pin_reset_key: materials.fetch(:pin_reset_key)
    )
    expect(started).to be_success
    completed = call(
      :pin_reset_complete,
      ceremony_id: started.payload.fetch(:ceremony_id),
      ceremony_token: started.payload.fetch(:ceremony_token),
      new_pin: "97531086",
      new_pin_confirmation: "97531086"
    )

    expect(completed).to be_success
    expect(RootSessionRecord.where(revoked_at: nil)).to be_empty
    expect(RootRecoveryCredentialRecord.find_by!(purpose: "pin_reset")).to have_attributes(
      status: "active",
      last_used_at: @now
    )
    @now += 30.seconds
    expect(call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: totp(secret)
    )).not_to be_success
    expect(call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "97531086",
      totp_code: totp(secret)
    )).to be_success
  end

  it "uses only the TOTP Recovery Key for re-enrollment and leaves both recovery credentials reusable" do
    _issued, initialized = activate_root
    materials = initialized.payload.fetch(:recovery_credentials)

    expect(call(
      :totp_recovery_start,
      account_identifier: "after-four-root",
      totp_recovery_key: materials.fetch(:pin_reset_key)
    )).not_to be_success

    started = call(
      :totp_recovery_start,
      account_identifier: "after-four-root",
      totp_recovery_key: materials.fetch(:totp_recovery_key)
    )
    expect(started).to be_success
    completed = call(
      :totp_recovery_confirm,
      ceremony_id: started.payload.fetch(:ceremony_id),
      ceremony_token: started.payload.fetch(:ceremony_token),
      totp_code: totp(started.payload.fetch(:manual_entry_key))
    )
    expect(completed).to be_success

    @now += 30.seconds
    reused = call(
      :totp_recovery_start,
      account_identifier: "after-four-root",
      totp_recovery_key: materials.fetch(:totp_recovery_key)
    )
    expect(reused).to be_success
    expect(RootRecoveryCredentialRecord.where(status: "active").count).to eq(2)
  end

  it "never accepts either recovery credential as a normal login factor" do
    _issued, initialized = activate_root
    @now += 30.seconds

    initialized.payload.fetch(:recovery_credentials).each_value do |recovery_key|
      expect(call(
        :authentication_verify,
        account_identifier: "after-four-root",
        pin: recovery_key,
        totp_code: recovery_key
      )).not_to be_success
    end
  end

  it "accepts only a narrow backward clock skew and consumes the matched step atomically" do
    _issued, initialized = activate_root
    secret = initialized.payload.fetch(:manual_entry_key)
    @now += 60.seconds

    previous_step_code = totp(secret, at: @now - 30.seconds)
    accepted = call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: previous_step_code
    )
    replayed = call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: previous_step_code
    )
    future_code = totp(secret, at: @now + 30.seconds)

    expect(accepted).to be_success
    expect(replayed).not_to be_success
    expect(call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: future_code
    )).not_to be_success
  end

  it "persists a Root lock after repeated failures without changing the generic failure result" do
    _issued, initialized = activate_root
    secret = initialized.payload.fetch(:manual_entry_key)
    @now += 30.seconds

    5.times do
      expect(call(
        :authentication_verify,
        account_identifier: "after-four-root",
        pin: "00000000",
        totp_code: totp(secret)
      )).not_to be_success
    end
    expect(PlatformRootRecord.first.pin_locked_until).to eq(@now + 15.minutes)
    expect(call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: totp(secret)
    )).not_to be_success

    @now += 15.minutes + 30.seconds
    expect(call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: totp(secret)
    )).to be_success
  end

  it "does not regenerate already-issued recovery materials on a bootstrap retry" do
    issued, initialized = initialize_root
    root = PlatformRootRecord.first
    original_pending_secret = root.pending_totp_secret
    original_verifiers = RootRecoveryCredentialRecord.order(:purpose).pluck(:verifier_digest)

    retried = call(
      :bootstrap_initialize,
      token: issued.payload.fetch(:bootstrap_token),
      account_identifier: "after-four-root",
      pin: "97531086",
      pin_confirmation: "97531086"
    )

    expect(retried).not_to be_success
    expect(root.reload.pending_totp_secret).to eq(original_pending_secret)
    expect(RootRecoveryCredentialRecord.order(:purpose).pluck(:verifier_digest)).to eq(original_verifiers)
    expect(initialized.payload.fetch(:recovery_credentials).length).to eq(2)
  end

  it "explicitly restarts an incomplete bootstrap after its one-time response is lost" do
    issued, lost_response = initialize_root

    restarted = call(
      :bootstrap_restart,
      token: issued.payload.fetch(:bootstrap_token)
    )
    replacement = call(
      :bootstrap_initialize,
      token: issued.payload.fetch(:bootstrap_token),
      account_identifier: "after-four-root",
      pin: "97531086",
      pin_confirmation: "97531086"
    )

    expect(restarted).to be_success
    expect(replacement).to be_success
    expect(replacement.payload.fetch(:manual_entry_key))
      .not_to eq(lost_response.payload.fetch(:manual_entry_key))
    expect(replacement.payload.fetch(:recovery_credentials).values)
      .not_to match_array(lost_response.payload.fetch(:recovery_credentials).values)
  end

  it "explicitly restarts an incomplete migration through its authenticated Root context" do
    root = PlatformRootRecord.create!(
      singleton_key: 1,
      email: "legacy-root@example.test",
      display_name: "Legacy Platform Root",
      webauthn_user_handle: SecureRandom.urlsafe_base64(32),
      status: "active",
      activated_at: @now,
      authentication_policy_version: "root-webauthn-v1"
    )
    context = Identity::Application::Contracts::TrustedPlatformContext.__send__(
      :issue,
      root_identity_id: root.id,
      session_id: SecureRandom.uuid,
      security_version: root.security_version
    )
    lost_response = call(
      :migration_initialize,
      context:,
      account_identifier: "after-four-root",
      pin: "86420975",
      pin_confirmation: "86420975"
    )

    restarted = call(:migration_restart, context:)
    replacement = call(
      :migration_initialize,
      context:,
      account_identifier: "after-four-root",
      pin: "97531086",
      pin_confirmation: "97531086"
    )

    expect(lost_response).to be_success
    expect(restarted).to be_success
    expect(replacement).to be_success
    expect(replacement.payload.fetch(:recovery_credentials).values)
      .not_to match_array(lost_response.payload.fetch(:recovery_credentials).values)
  end

  it "uses a fresh TOTP for privileged step-up and never a WebAuthn credential" do
    _issued, initialized = activate_root
    secret = initialized.payload.fetch(:manual_entry_key)
    @now += 30.seconds
    session = call(
      :authentication_verify,
      account_identifier: "after-four-root",
      pin: "86420975",
      totp_code: totp(secret)
    )
    context = call(
      :authenticate_session,
      cookie_value: session.payload.fetch(:cookie_value)
    ).payload.fetch(:context)
    @now += 30.seconds

    verified = call(
      :step_up_verify,
      context:,
      action_code: "platform.brand.create",
      totp_code: totp(secret)
    )

    expect(verified).to be_success
    expect(call(
      :assurance_valid,
      context:,
      action_code: "platform.brand.create"
    )).to be_success
    expect(call(
      :step_up_verify,
      context:,
      action_code: "platform.brand.create",
      totp_code: totp(secret)
    )).not_to be_success
    assurance = Identity::Infrastructure::Persistence::PlatformRootStepUpAssuranceRecord.last
    expect(assurance).to have_attributes(
      authentication_method: "totp",
      credential_id: nil
    )
  end
end
