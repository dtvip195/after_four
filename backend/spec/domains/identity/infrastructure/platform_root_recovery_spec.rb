require "rails_helper"
require "webauthn/fake_client"

RSpec.describe Identity::Infrastructure::Adapters::WebauthnPlatformRootAuthentication do
  include ActiveSupport::Testing::TimeHelpers

  RootRecord = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord
  CredentialRecord = Identity::Infrastructure::Persistence::PlatformRootWebauthnCredentialRecord
  SessionRecord = Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord
  CeremonyRecord = Identity::Infrastructure::Persistence::PlatformRootWebauthnCeremonyRecord
  RecoveryMaterialRecord = Identity::Infrastructure::Persistence::PlatformRootRecoveryMaterialRecord
  RecoveryRequestRecord = Identity::Infrastructure::Persistence::PlatformRootRecoveryRequestRecord
  EventRecord = Platform::Administration::Infrastructure::Persistence::EventRecord
  WebauthnManagedDeviceRecord = Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord

  let(:origin) { "http://localhost:5173" }
  let(:use_case) do
    Identity::Application::UseCases::PlatformRootAuthentication.new(adapter: adapter)
  end
  let(:adapter) do
    described_class.new(audit_log: PlatformAdministrationAuditLog.new, clock: -> { @now })
  end

  around do |example|
    travel_to(Time.utc(2026, 12, 6, 12), with_usec: true) { example.run }
  end

  before do
    @now = Time.current
    @managed_device = WebauthnManagedDeviceRecord.create!(
      identity_digest: Digest::SHA256.hexdigest("webauthn-spec-managed-device"),
      label: "Thiết bị kiểm thử Root",
      platform: "macos",
      status: "active",
      registered_at: @now - 1.hour,
      approved_at: @now - 30.minutes,
      registered_by_platform_root_identity_id: SecureRandom.uuid,
      approved_by_platform_root_identity_id: SecureRandom.uuid,
      approval_reason: "Disposable test enrollment"
    )
    @clients = [ fake_client, fake_client ]
    bootstrap_root!
  end

  def fake_client
    WebAuthn::FakeClient.new(origin, authenticator: WebAuthn::FakeAuthenticator.new)
  end

  def call(operation, **input)
    if %i[authentication_verify authenticate_session].include?(operation)
      input[:managed_device_id] ||= @managed_device.id
    end
    use_case.call(operation:, **input)
  end

  def registration_credential(client, public_key, backup_eligibility: false)
    client.create(
      challenge: public_key.fetch("challenge") { public_key.fetch(:challenge) },
      user_verified: true,
      backup_eligibility:
    )
  end

  def assertion_credential(client, public_key)
    client.get(
      challenge: public_key.fetch("challenge") { public_key.fetch(:challenge) },
      user_verified: true
    )
  end

  def bootstrap_root!
    issued = call(
      :issue_bootstrap,
      email: "root@example.test",
      display_name: "Root"
    )
    expect(issued).to be_success
    @bootstrap_token = issued.payload.fetch(:bootstrap_token)

    first = bootstrap_factor(@clients.fetch(0), nickname: "Primary", attachment: "platform")
    expect(first.payload).to include(activated: false, factor_count: 1)
    second = bootstrap_factor(@clients.fetch(1), nickname: "Roaming", attachment: "cross-platform")
    expect(second.payload).to include(activated: true, factor_count: 2)
    @recovery_codes = second.payload.fetch(:recovery_materials).to_h do |material|
      [ material.fetch(:custodian_label), material.fetch(:recovery_code) ]
    end
  end

  def bootstrap_factor(client, nickname:, attachment:)
    options = call(:bootstrap_options, token: @bootstrap_token)
    expect(options).to be_success
    call(
      :bootstrap_verify,
      token: @bootstrap_token,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: registration_credential(client, options.payload.fetch(:public_key)),
      nickname:,
      authenticator_attachment: attachment
    )
  end

  def authenticate(client = @clients.fetch(0))
    options = call(:authentication_options)
    expect(options).to be_success
    verified = call(
      :authentication_verify,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: assertion_credential(client, options.payload.fetch(:public_key)),
      client_label: "RSpec"
    )
    expect(verified).to be_success
    session = call(:authenticate_session, cookie_value: verified.payload.fetch(:cookie_value))
    expect(session).to be_success
    [ session.payload.fetch(:context), verified.payload.fetch(:cookie_value) ]
  end

  def step_up(context:, client:, action_code:, target_id: nil)
    options = call(:step_up_options, context:, action_code:, target_id:)
    expect(options).to be_success
    call(
      :step_up_verify,
      context:,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: assertion_credential(client, options.payload.fetch(:public_key)),
      target_id:
    )
  end

  def add_factor(context:, authenticating_client: @clients.fetch(0), attachment: "cross-platform")
    expect(step_up(
      context:,
      client: authenticating_client,
      action_code: "platform.root.factor.manage"
    )).to be_success
    options = call(:factor_options, context:)
    expect(options).to be_success
    client = fake_client
    result = call(
      :factor_verify,
      context:,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: registration_credential(client, options.payload.fetch(:public_key)),
      nickname: "Replacement",
      authenticator_attachment: attachment
    )
    expect(result).to be_success
    [ client, CredentialRecord.find(result.payload.fetch(:credential_id)) ]
  end

  def initiate_recovery
    call(
      :initiate_recovery,
      recovery_code: @recovery_codes.fetch("offline-custodian-a"),
      reason: "All authenticators were lost"
    )
  end

  def approve_recovery(request_id)
    call(
      :approve_recovery,
      request_id:,
      recovery_code: @recovery_codes.fetch("offline-custodian-b")
    )
  end

  def authorize_recovery(request_id)
    call(
      :authorize_recovery,
      request_id:,
      initiating_code: @recovery_codes.fetch("offline-custodian-a"),
      approving_code: @recovery_codes.fetch("offline-custodian-b")
    )
  end

  def ready_recovery
    initiated = initiate_recovery
    expect(initiated).to be_success
    request_id = initiated.payload.fetch(:recovery_request_id)
    expect(approve_recovery(request_id)).to be_success
    @now += 31.minutes
    authorized = authorize_recovery(request_id)
    expect(authorized).to be_success
    [ request_id, authorized.payload.fetch(:enrollment_token) ]
  end

  def register_recovery_factor(token:, client:, nickname:, attachment:)
    options = call(:recovery_options, token:)
    expect(options).to be_success
    call(
      :recovery_verify,
      token:,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: registration_credential(client, options.payload.fetch(:public_key)),
      nickname:,
      authenticator_attachment: attachment
    )
  end

  it "registers a replacement factor and removes a factor without violating policy" do
    context, = authenticate
    _replacement_client, replacement = add_factor(context:)
    removed = CredentialRecord.where(recovery_request_id: nil).where.not(id: replacement.id).last
    expect(step_up(
      context:, client: @clients.fetch(0),
      action_code: "platform.root.factor.revoke", target_id: removed.id
    )).to be_success

    result = call(
      :factor_revoke,
      context:,
      credential_id: removed.id,
      reason: "Scheduled factor removal"
    )

    expect(result).to be_success
    expect(removed.reload).to have_attributes(
      revoked_at: @now,
      revocation_reason: "Scheduled factor removal"
    )
  end

  it "revokes every existing session when a compromised factor is revoked" do
    context, cookie = authenticate
    _replacement_client, replacement = add_factor(context:)
    compromised = CredentialRecord.where.not(id: replacement.id).last
    original_version = RootRecord.first.security_version
    expect(step_up(
      context:, client: @clients.fetch(0),
      action_code: "platform.root.factor.revoke", target_id: compromised.id
    )).to be_success

    expect(call(
      :factor_revoke,
      context:,
      credential_id: compromised.id,
      reason: "Suspected compromise"
    )).to be_success

    expect(RootRecord.first.reload.security_version).to eq(original_version + 1)
    expect(SessionRecord.where(revoked_at: nil)).to be_empty
    expect(call(:authenticate_session, cookie_value: cookie)).not_to be_success
  end

  it "recovers from loss of one factor by adding its replacement before revocation" do
    context, = authenticate
    _replacement_client, replacement = add_factor(context:)
    lost = CredentialRecord.where.not(id: replacement.id).find_by!(nickname: "Roaming")
    expect(step_up(
      context:, client: @clients.fetch(0),
      action_code: "platform.root.factor.revoke", target_id: lost.id
    )).to be_success

    expect(call(
      :factor_revoke, context:, credential_id: lost.id, reason: "Factor lost"
    )).to be_success
    expect(CredentialRecord.where(revoked_at: nil).count).to eq(2)
  end

  it "rotates offline custody material under a fresh Root step-up without exposing secrets to audit" do
    context, = authenticate
    expect(step_up(
      context:,
      client: @clients.fetch(0),
      action_code: "platform.root.recovery_material.rotate"
    )).to be_success

    rotated = call(
      :rotate_recovery_materials,
      context:,
      reason: "Custodian A handover"
    )

    expect(rotated).to be_success
    replacement_codes = rotated.payload.fetch(:recovery_materials).to_h do |material|
      [ material.fetch(:custodian_label), material.fetch(:recovery_code) ]
    end
    expect(replacement_codes.keys).to contain_exactly(*described_class::RECOVERY_CUSTODIAN_LABELS)
    expect(RecoveryMaterialRecord.where(status: "revoked", revoked_at: @now).count).to eq(2)
    expect(RecoveryMaterialRecord.where(status: "active").count).to eq(2)
    expect(call(
      :initiate_recovery,
      recovery_code: @recovery_codes.fetch("offline-custodian-a"),
      reason: "Old code replay"
    )).not_to be_success
    expect(call(
      :initiate_recovery,
      recovery_code: replacement_codes.fetch("offline-custodian-a"),
      reason: "Replacement custody verification"
    )).to be_success

    event = EventRecord.find_by!(action: "platform.root.recovery_material.rotated")
    expect(event.metadata).to include(
      "reason" => "Custodian A handover",
      "prior_materials_revoked" => 2
    )
    serialized_event = event.attributes.to_json
    expect((@recovery_codes.values + replacement_codes.values)).to all(
      satisfy { |code| !serialized_event.include?(code) }
    )
  end

  it "requires a fresh Root step-up before rotating offline custody material" do
    context, = authenticate

    result = call(
      :rotate_recovery_materials,
      context:,
      reason: "Unverified rotation attempt"
    )

    expect(result).not_to be_success
    expect(RecoveryMaterialRecord.where(status: "active").count).to eq(2)
    expect(RecoveryMaterialRecord.where(status: "revoked")).to be_empty
  end

  it "recovers after all factors are lost without creating a second Root" do
    old_credential_ids = CredentialRecord.pluck(:id)
    _request_id, token = ready_recovery
    first = register_recovery_factor(
      token:, client: fake_client, nickname: "Recovered primary", attachment: "platform"
    )
    expect(first.payload).to include(activated: false, factor_count: 1)
    second = register_recovery_factor(
      token:, client: fake_client, nickname: "Recovered roaming", attachment: "cross-platform"
    )

    expect(second).to be_success
    expect(second.payload).to include(activated: true, factor_count: 2)
    expect(second.payload.fetch(:recovery_materials).length).to eq(2)
    expect(RootRecord.count).to eq(1)
    expect(RootRecord.first).to have_attributes(status: "active", recovery_locked_at: nil)
    expect(CredentialRecord.where(id: old_credential_ids, revoked_at: nil)).to be_empty
  end

  it "rejects expired recovery enrollment evidence" do
    _request_id, token = ready_recovery
    @now += 31.minutes

    expect(call(:recovery_options, token:)).not_to be_success
  end

  it "rejects replay of a recovery token and a claimed ceremony" do
    _request_id, token = ready_recovery
    client = fake_client
    options = call(:recovery_options, token:)
    credential = registration_credential(client, options.payload.fetch(:public_key))
    first = call(
      :recovery_verify,
      token:,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential:,
      nickname: "Recovered primary",
      authenticator_attachment: "platform"
    )
    replay = call(
      :recovery_verify,
      token:,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential:,
      nickname: "Replay",
      authenticator_attachment: "platform"
    )

    expect(first).to be_success
    expect(replay).not_to be_success
  end

  it "rejects unauthorized initiation and same-custodian approval attempts" do
    expect(call(
      :initiate_recovery, recovery_code: "not-a-recovery-code", reason: "Attack"
    )).not_to be_success
    expect(RootRecord.first).to have_attributes(status: "active")

    initiated = initiate_recovery
    expect(call(
      :approve_recovery,
      request_id: initiated.payload.fetch(:recovery_request_id),
      recovery_code: @recovery_codes.fetch("offline-custodian-a")
    )).not_to be_success
    expect(call(
      :authorize_recovery,
      request_id: initiated.payload.fetch(:recovery_request_id),
      initiating_code: @recovery_codes.fetch("offline-custodian-a"),
      approving_code: "unavailable-second-custodian"
    )).not_to be_success
    expect(RecoveryRequestRecord.find(initiated.payload.fetch(:recovery_request_id))).to have_attributes(
      status: "pending"
    )
  end

  it "invalidates an attacker-controlled session as soon as recovery starts" do
    _context, cookie = authenticate

    expect(initiate_recovery).to be_success

    expect(call(:authenticate_session, cookie_value: cookie)).not_to be_success
    expect(RootRecord.first.reload).to have_attributes(status: "recovery_locked")
  end

  it "keeps every pre-recovery session invalid after successful recovery" do
    _context, cookie = authenticate
    _request_id, token = ready_recovery
    register_recovery_factor(
      token:, client: fake_client, nickname: "Recovered primary", attachment: "platform"
    )
    register_recovery_factor(
      token:, client: fake_client, nickname: "Recovered roaming", attachment: "cross-platform"
    )

    expect(SessionRecord.where(revoked_at: nil)).to be_empty
    expect(call(:authenticate_session, cookie_value: cookie)).not_to be_success
  end

  it "records complete recovery and factor lifecycle audit evidence without secrets" do
    request_id, token = ready_recovery
    register_recovery_factor(
      token:, client: fake_client, nickname: "Recovered primary", attachment: "platform"
    )
    register_recovery_factor(
      token:, client: fake_client, nickname: "Recovered roaming", attachment: "cross-platform"
    )

    actions = EventRecord.order(:occurred_at, :id).pluck(:action)
    expect(actions).to include(
      "platform.root.recovery.initiated",
      "platform.root.recovery.approved",
      "platform.root.recovery.enrollment_authorized",
      "platform.root.recovery.factor_registered"
    )
    serialized_events = EventRecord.where(target_id: request_id).map(&:attributes).to_json
    expect(serialized_events).not_to include(token)
    expect(@recovery_codes.values).to all(satisfy { |code| !serialized_events.include?(code) })
  end

  it "cancels a failed recovery and restores old factors while leaving sessions revoked" do
    _context, cookie = authenticate
    request_id, token = ready_recovery
    partial = register_recovery_factor(
      token:, client: fake_client, nickname: "Partial recovery", attachment: "platform"
    )
    expect(partial.payload).to include(activated: false)

    cancelled = call(
      :cancel_recovery,
      request_id:,
      initiating_code: @recovery_codes.fetch("offline-custodian-a"),
      approving_code: @recovery_codes.fetch("offline-custodian-b"),
      reason: "Recovery authenticator failed validation"
    )

    expect(cancelled).to be_success
    expect(RootRecord.first.reload).to have_attributes(status: "active", recovery_locked_at: nil)
    expect(CredentialRecord.where(recovery_request_id: request_id, revoked_at: nil)).to be_empty
    expect(CredentialRecord.where(recovery_request_id: nil, revoked_at: nil).count).to eq(2)
    expect(call(:authenticate_session, cookie_value: cookie)).not_to be_success
  end

  it "fails closed after an incomplete enrollment expires and permits only dual-custodian cancellation" do
    request_id, token = ready_recovery
    first = register_recovery_factor(
      token:, client: fake_client, nickname: "Incomplete replacement", attachment: "platform"
    )
    expect(first.payload).to include(activated: false, factor_count: 1)
    old_credential_ids = CredentialRecord.where(recovery_request_id: nil).pluck(:id)
    @now += 31.minutes

    expect(call(:recovery_options, token:)).not_to be_success
    expect(RootRecord.first).to have_attributes(status: "recovery_locked")
    expect(CredentialRecord.where(id: old_credential_ids, revoked_at: nil).count).to eq(2)
    expect(call(
      :cancel_recovery,
      request_id:,
      initiating_code: @recovery_codes.fetch("offline-custodian-a"),
      approving_code: "missing-second-custodian",
      reason: "Attempted one-custodian cancellation"
    )).not_to be_success

    cancelled = call(
      :cancel_recovery,
      request_id:,
      initiating_code: @recovery_codes.fetch("offline-custodian-a"),
      approving_code: @recovery_codes.fetch("offline-custodian-b"),
      reason: "Expired incomplete enrollment"
    )
    expect(cancelled).to be_success
    expect(RootRecord.first.reload).to have_attributes(status: "active")
  end

  it "binds step-up to its original target and consumes a substituted attempt" do
    context, = authenticate
    target = CredentialRecord.first.id
    substitute = CredentialRecord.last.id
    options = call(
      :step_up_options,
      context:,
      action_code: "platform.root.factor.revoke",
      target_id: target
    )
    credential = assertion_credential(@clients.fetch(0), options.payload.fetch(:public_key))

    substituted = call(
      :step_up_verify,
      context:,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential:,
      target_id: substitute
    )
    replay = call(
      :step_up_verify,
      context:,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential:,
      target_id: target
    )

    expect(substituted).not_to be_success
    expect(replay).not_to be_success
    expect(CeremonyRecord.find(options.payload.fetch(:ceremony_id))).to have_attributes(
      outcome: "failed",
      target_id: target
    )
  end
end
