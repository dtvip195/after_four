require "rails_helper"
require "webauthn/fake_client"

RSpec.describe "Platform Root bootstrap resume" do
  include ActiveSupport::Testing::TimeHelpers

  let(:use_case) do
    Identity::Application::UseCases::PlatformRootAuthentication.new(adapter: adapter)
  end
  let(:adapter) do
    Identity::Infrastructure::Adapters::WebauthnPlatformRootAuthentication.new(
      audit_log: PlatformAdministrationAuditLog.new,
      clock: -> { @now }
    )
  end

  around do |example|
    travel_to(Time.utc(2026, 12, 7, 1), with_usec: true) { example.run }
  end

  before do
    @now = Time.current
    issued = use_case.call(
      operation: :issue_bootstrap,
      email: "root@example.test",
      display_name: "Root",
      lifetime_seconds: 15.minutes.to_i
    )
    expect(issued).to be_success
    @bootstrap_token = issued.payload.fetch(:bootstrap_token)
    @root = root_record_class.find(issued.payload.fetch(:root_identity_id))
    create_existing_credentials!
    @stale_options = use_case.call(operation: :bootstrap_options, token: @bootstrap_token)
    expect(@stale_options).to be_success
    @now += 16.minutes
  end

  it "binds the resumed token to its Root, purpose, and generation while exposing persisted status" do
    result = resume_bootstrap
    token = result.payload.fetch(:bootstrap_token)

    expect(@root.reload).to have_attributes(
      bootstrap_token_purpose: "bootstrap_resume",
      bootstrap_token_generation: 2
    )
    expect(use_case.call(operation: :bootstrap_status, token: @bootstrap_token)).not_to be_success
    expect(use_case.call(operation: :bootstrap_status, token: token).payload).to include(
      root_identity_id: @root.id,
      root_status: "pending_bootstrap",
      factor_count: 4,
      next_factor_ordinal: 5,
      policy_satisfied: false,
      token_expires_at: @now + 15.minutes
    )
  end

  it "fails closed and audits a resume request whose expected factor state does not match" do
    result = use_case.call(
      operation: :resume_bootstrap,
      root_identity_id: @root.id,
      expected_active_factor_count: 3,
      expected_qualifying_factor_count: 0,
      reason: "Initial bootstrap token expired",
      authorization_reference: "owner-authorization-2026-12-07",
      lifetime_seconds: 15.minutes.to_i
    )

    expect(result).not_to be_success
    expect(@root.reload).to have_attributes(
      status: "pending_bootstrap",
      bootstrap_token_purpose: "initial_bootstrap",
      bootstrap_token_generation: 1
    )
    event = event_record_class.find_by!(action: "platform.root.bootstrap.resume_denied")
    expect(event).to have_attributes(target_id: @root.id, outcome: "denied")
    expect(event.metadata).to include("reason_code" => "factor_state_mismatch")
  end

  it "invalidates old ceremonies and binds new ceremonies to the resumed generation" do
    token = resume_bootstrap.payload.fetch(:bootstrap_token)
    stale_ceremony = Identity::Infrastructure::Persistence::PlatformRootWebauthnCeremonyRecord.find(
      @stale_options.payload.fetch(:ceremony_id)
    )

    expect(stale_ceremony).to have_attributes(outcome: "expired", consumed_at: @now)

    options = use_case.call(operation: :bootstrap_options, token: token)
    expect(options).to be_success
    expect(options.payload).to include(factor_count: 4, next_factor_ordinal: 5)
    serialized_public_key = JSON.parse(options.payload.fetch(:public_key).to_json)
    expect(serialized_public_key.dig("authenticatorSelection", "authenticatorAttachment"))
      .to eq("cross-platform")
    expect(Identity::Infrastructure::Persistence::PlatformRootWebauthnCeremonyRecord.find(
      options.payload.fetch(:ceremony_id)
    ).bootstrap_token_generation).to eq(2)
  end

  it "rejects and audits another reissue while a resume token is still live" do
    expect(resume_bootstrap).to be_success

    second = resume_bootstrap

    expect(second).not_to be_success
    denied = event_record_class.where(action: "platform.root.bootstrap.resume_denied").order(:occurred_at).last
    expect(denied).to have_attributes(target_id: @root.id, outcome: "denied")
    expect(denied.metadata).to include("reason_code" => "live_token_exists")
  end

  it "consumes the resumed token after one nonqualifying factor without activating Root" do
    token = resume_bootstrap.payload.fetch(:bootstrap_token)
    result = register_resumed_factor(token:, backup_eligibility: true)

    expect(result).to be_success
    expect(result.payload).to include(activated: false, factor_count: 5)
    expect(@root.reload).to have_attributes(
      status: "pending_bootstrap",
      activated_at: nil,
      bootstrap_token_digest: nil,
      bootstrap_expires_at: nil,
      bootstrap_token_purpose: nil
    )
    expect(use_case.call(operation: :bootstrap_status, token: token)).not_to be_success
    expect(Identity::Infrastructure::Persistence::PlatformRootRecoveryMaterialRecord.count).to eq(0)
    expect(Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord.count).to eq(0)
  end

  it "activates only after Factor 5 satisfies the approved policy and then rejects token replay" do
    existing_ids = credential_record_class.order(:created_at).pluck(:id)
    token = resume_bootstrap.payload.fetch(:bootstrap_token)
    result = register_resumed_factor(token:, backup_eligibility: false)

    expect(result).to be_success
    expect(result.payload).to include(activated: true, factor_count: 5)
    expect(result.payload.fetch(:recovery_materials).length).to eq(2)
    expect(@root.reload).to have_attributes(
      status: "active",
      bootstrap_token_digest: nil,
      bootstrap_expires_at: nil,
      bootstrap_token_purpose: nil
    )
    expect(credential_record_class.where(id: existing_ids, revoked_at: nil).count).to eq(4)
    expect(Identity::Infrastructure::Persistence::PlatformRootRecoveryMaterialRecord
      .where(status: "active").count).to eq(2)
    expect(Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord.count).to eq(0)
    expect(use_case.call(operation: :bootstrap_status, token: token)).not_to be_success
    expect(event_record_class.find_by!(action: "platform.root.bootstrap.resume_consumed")).to have_attributes(
      target_id: @root.id,
      outcome: "succeeded"
    )
  end

  it "rejects a mismatched Root identity and an expired resumed token" do
    expect(use_case.call(
      operation: :resume_bootstrap,
      root_identity_id: SecureRandom.uuid,
      expected_active_factor_count: 4,
      expected_qualifying_factor_count: 0,
      reason: "Wrong Root",
      authorization_reference: "owner-authorization-2026-12-07"
    )).not_to be_success
    expect(root_record_class.count).to eq(1)

    token = resume_bootstrap.payload.fetch(:bootstrap_token)
    @now += 16.minutes
    expect(use_case.call(operation: :bootstrap_status, token: token)).not_to be_success
  end

  it "rejects every attempt to create a second singleton Root" do
    second = use_case.call(
      operation: :issue_bootstrap,
      email: "second-root@example.test",
      display_name: "Second Root"
    )

    expect(second).not_to be_success
    expect(root_record_class.count).to eq(1)
  end

  it "reissues bootstrap authority for the existing pending Root without changing its factors" do
    existing_credentials = credential_record_class.order(:created_at).pluck(
      :id, :credential_id, :authenticator_attachment, :backup_eligible, :backed_up, :revoked_at
    )

    result = use_case.call(
      operation: :resume_bootstrap,
      root_identity_id: @root.id,
      expected_active_factor_count: 4,
      expected_qualifying_factor_count: 0,
      reason: "Initial bootstrap token expired",
      authorization_reference: "owner-authorization-2026-12-07",
      lifetime_seconds: 15.minutes.to_i
    )

    expect(result).to be_success
    expect(result.payload).to include(
      root_identity_id: @root.id,
      factor_count: 4,
      next_factor_ordinal: 5,
      expires_at: @now + 15.minutes
    )
    expect(result.payload.fetch(:bootstrap_token)).to be_present
    expect(root_record_class.count).to eq(1)
    expect(@root.reload).to have_attributes(status: "pending_bootstrap", activated_at: nil)
    expect(credential_record_class.order(:created_at).pluck(
      :id, :credential_id, :authenticator_attachment, :backup_eligible, :backed_up, :revoked_at
    )).to eq(existing_credentials)
    expect(event_record_class.find_by!(action: "platform.root.bootstrap.resume_issued")).to have_attributes(
      target_id: @root.id,
      outcome: "succeeded"
    )
  end

  def create_existing_credentials!
    [
      [ "Primary one", "platform", true, true ],
      [ "Primary two", "platform", true, true ],
      [ "Device-bound platform", "platform", false, false ],
      [ "Synced roaming", "cross-platform", true, true ]
    ].each_with_index do |(nickname, attachment, backup_eligible, backed_up), index|
      credential_record_class.create!(
        platform_root_identity_id: @root.id,
        credential_id: "existing-credential-#{index}",
        public_key: "test-public-key-#{index}",
        sign_count: 0,
        nickname:,
        authenticator_attachment: attachment,
        transports: [],
        backup_eligible:,
        backed_up:
      )
    end
  end

  def register_resumed_factor(token:, backup_eligibility:)
    options = use_case.call(operation: :bootstrap_options, token:)
    expect(options).to be_success
    client = WebAuthn::FakeClient.new(
      "http://localhost:5173",
      authenticator: WebAuthn::FakeAuthenticator.new
    )
    public_key = options.payload.fetch(:public_key)
    credential = client.create(
      challenge: public_key.fetch("challenge") { public_key.fetch(:challenge) },
      user_verified: true,
      backup_eligibility:
    )
    use_case.call(
      operation: :bootstrap_verify,
      token:,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential:,
      nickname: "Factor 5",
      authenticator_attachment: "cross-platform"
    )
  end

  def root_record_class
    Identity::Infrastructure::Persistence::PlatformRootIdentityRecord
  end

  def credential_record_class
    Identity::Infrastructure::Persistence::PlatformRootWebauthnCredentialRecord
  end

  def event_record_class
    Platform::Administration::Infrastructure::Persistence::EventRecord
  end

  def resume_bootstrap
    use_case.call(
      operation: :resume_bootstrap,
      root_identity_id: @root.id,
      expected_active_factor_count: 4,
      expected_qualifying_factor_count: 0,
      reason: "Initial bootstrap token expired",
      authorization_reference: "owner-authorization-2026-12-07",
      lifetime_seconds: 15.minutes.to_i
    )
  end
end
