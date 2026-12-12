require "rails_helper"
require "webauthn/fake_client"

RSpec.describe "Platform Root existing-credential bootstrap" do
  include ActiveSupport::Testing::TimeHelpers

  let(:canonical_policy) { Identity::Domain::Policies::PlatformRootFactorPolicy.new }
  let(:development_policy) { Identity::Domain::Policies::DevelopmentPlatformRootFactorPolicy.new }
  let(:canonical_use_case) { use_case_for(canonical_policy) }
  let(:development_adapter) { adapter_for(development_policy) }
  let(:development_use_case) do
    Identity::Application::UseCases::PlatformRootAuthentication.new(adapter: development_adapter)
  end
  let(:origin) { "http://localhost:5173" }

  around do |example|
    travel_to(Time.utc(2026, 12, 7, 3), with_usec: true) { example.run }
  end

  before do
    @now = Time.current
    @authenticators = Array.new(4) { WebAuthn::FakeAuthenticator.new }
    @clients = @authenticators.map do |authenticator|
      WebAuthn::FakeClient.new(origin, authenticator:)
    end
    issued = canonical_use_case.call(
      operation: :issue_bootstrap,
      email: "root@example.test",
      display_name: "Root",
      lifetime_seconds: 15.minutes.to_i
    )
    @root = root_record_class.find(issued.payload.fetch(:root_identity_id))
    @initial_token = issued.payload.fetch(:bootstrap_token)
    register_four_nonqualifying_credentials!
    @credential_identity = credential_record_class.order(:id).pluck(
      :id, :credential_id, :public_key, :nickname, :authenticator_attachment,
      :transports, :backup_eligible, :backed_up, :revoked_at
    )
    @historical_event_ids = event_record_class.order(:id).pluck(:id)
    @now += 16.minutes
    resumed = development_use_case.call(
      operation: :resume_bootstrap,
      root_identity_id: @root.id,
      expected_active_factor_count: 4,
      expected_qualifying_factor_count: 0,
      reason: "Continue Development bootstrap with an existing credential",
      authorization_reference: "owner-development-test",
      lifetime_seconds: 15.minutes.to_i
    )
    expect(resumed).to be_success, {
      root: @root.reload.slice(:status, :bootstrap_expires_at, :bootstrap_token_purpose,
        :bootstrap_token_generation),
      active_credentials: credential_record_class.where(revoked_at: nil).count,
      qualifying_credentials: credential_record_class.where(
        revoked_at: nil,
        authenticator_attachment: "cross-platform",
        backup_eligible: false
      ).count
    }.inspect
    @resume_token = resumed.payload.fetch(:bootstrap_token)
  end

  it "activates the pending Development Root with a fresh assertion without registering Factor 5" do
    status = development_use_case.call(operation: :bootstrap_status, token: @resume_token)
    expect(status.payload).to include(
      policy_version: development_policy.version,
      existing_credential_assertion_available: true
    )
    expect(development_use_case.call(
      operation: :bootstrap_options,
      token: @resume_token
    )).not_to be_success

    options = development_use_case.call(
      operation: :bootstrap_existing_credential_options,
      token: @resume_token
    )

    expect(options).to be_success
    expect(options.payload).to include(factor_count: 4, policy_version: development_policy.version)
    public_key = JSON.parse(options.payload.fetch(:public_key).to_json)
    expect(public_key.fetch("allowCredentials").length).to eq(4)

    result = development_use_case.call(
      operation: :bootstrap_existing_credential_verify,
      token: @resume_token,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: assertion_credential(@clients.fetch(0), public_key)
    )

    expect(result).to be_success
    expect(result.payload).to include(activated: true, factor_count: 4,
      policy_version: development_policy.version)
    expect(result.payload.fetch(:recovery_materials).length).to eq(2)
    expect(@root.reload).to have_attributes(status: "active", bootstrap_token_digest: nil)
    expect(credential_record_class.count).to eq(4)
    expect(credential_record_class.order(:id).pluck(
      :id, :credential_id, :public_key, :nickname, :authenticator_attachment,
      :transports, :backup_eligible, :backed_up, :revoked_at
    )).to eq(@credential_identity)
    expect(event_record_class.where(id: @historical_event_ids).count).to eq(@historical_event_ids.length)
    expect(session_record_class.count).to eq(0)
    expect(recovery_material_record_class.where(status: "active").count).to eq(2)
    expect(development_use_case.call(operation: :authentication_options)).to be_success
    expect(canonical_use_case.call(operation: :authentication_options)).not_to be_success
    expect(event_record_class.find_by!(
      action: "platform.root.bootstrap.existing_credential_verified"
    )).to have_attributes(outcome: "succeeded", policy_version: development_policy.version)
    expect(development_use_case.call(
      operation: :bootstrap_existing_credential_verify,
      token: @resume_token,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: assertion_credential(@clients.fetch(0), public_key)
    )).not_to be_success
  end

  it "rejects an expired token and a token evaluated under the wrong policy" do
    expect(canonical_use_case.call(
      operation: :bootstrap_existing_credential_options,
      token: @resume_token
    )).not_to be_success

    @now += 16.minutes
    expect(development_use_case.call(
      operation: :bootstrap_existing_credential_options,
      token: @resume_token
    )).not_to be_success
    expect(ceremony_record_class.where(purpose: "bootstrap_assertion")).to be_empty
  end

  it "rejects an assertion whose ceremony policy version was substituted" do
    options = existing_credential_options
    ceremony_record_class.find(options.payload.fetch(:ceremony_id)).update!(
      policy_version: canonical_policy.version
    )

    expect(development_use_case.call(
      operation: :bootstrap_existing_credential_verify,
      token: @resume_token,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: assertion_credential(@clients.fetch(0), options.payload.fetch(:public_key))
    )).not_to be_success
    expect(@root.reload.status).to eq("pending_bootstrap")
  end

  it "fails closed for assertions with invalid challenge, origin, RP ID, or user verification" do
    invalid_assertions = {
      challenge: lambda do |_public_key|
        assertion_credential(@clients.fetch(0), { "challenge" => WebAuthn::Encoder.new.encode("wrong") })
      end,
      origin: lambda do |public_key|
        client = WebAuthn::FakeClient.new("https://untrusted.example", authenticator: @authenticators.fetch(0))
        client.get(challenge: challenge_from(public_key), rp_id: "localhost", user_verified: true)
      end,
      rp_id: lambda do |public_key|
        credentials = @authenticators.fetch(0).instance_variable_get(:@credentials)
        credentials["untrusted.example"] = credentials.fetch("localhost")
        @clients.fetch(0).get(
          challenge: challenge_from(public_key),
          rp_id: "untrusted.example",
          user_verified: true
        )
      end,
      user_verification: lambda do |public_key|
        assertion_credential(@clients.fetch(0), public_key, user_verified: false)
      end
    }

    invalid_assertions.each do |name, build_assertion|
      options = existing_credential_options
      result = development_use_case.call(
        operation: :bootstrap_existing_credential_verify,
        token: @resume_token,
        ceremony_id: options.payload.fetch(:ceremony_id),
        credential: build_assertion.call(options.payload.fetch(:public_key))
      )

      expect(result).not_to be_success, "#{name} assertion must fail closed"
      expect(@root.reload.status).to eq("pending_bootstrap")
      expect(session_record_class.count).to eq(0)
      expect(recovery_material_record_class.count).to eq(0)
    end
  end

  def use_case_for(policy)
    Identity::Application::UseCases::PlatformRootAuthentication.new(adapter: adapter_for(policy))
  end

  def adapter_for(policy)
    Identity::Infrastructure::Adapters::WebauthnPlatformRootAuthentication.new(
      audit_log: PlatformAdministrationAuditLog.new,
      clock: -> { @now },
      factor_policy: policy
    )
  end

  def register_four_nonqualifying_credentials!
    @clients.each_with_index do |client, index|
      options = canonical_use_case.call(operation: :bootstrap_options, token: @initial_token)
      result = canonical_use_case.call(
        operation: :bootstrap_verify,
        token: @initial_token,
        ceremony_id: options.payload.fetch(:ceremony_id),
        credential: client.create(
          challenge: challenge_from(options.payload.fetch(:public_key)),
          user_verified: true,
          backup_eligibility: true
        ),
        nickname: "Existing factor #{index + 1}",
        authenticator_attachment: index == 3 ? "cross-platform" : "platform"
      )
      expect(result).to be_success
      expect(result.payload.fetch(:activated)).to be(false)
    end
  end

  def assertion_credential(client, public_key, user_verified: true)
    client.get(challenge: challenge_from(public_key), user_verified:)
  end

  def existing_credential_options
    result = development_use_case.call(
      operation: :bootstrap_existing_credential_options,
      token: @resume_token
    )
    expect(result).to be_success
    result
  end

  def challenge_from(public_key)
    public_key.fetch("challenge") { public_key.fetch(:challenge) }
  end

  def root_record_class
    Identity::Infrastructure::Persistence::PlatformRootIdentityRecord
  end

  def credential_record_class
    Identity::Infrastructure::Persistence::PlatformRootWebauthnCredentialRecord
  end

  def session_record_class
    Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord
  end

  def ceremony_record_class
    Identity::Infrastructure::Persistence::PlatformRootWebauthnCeremonyRecord
  end

  def recovery_material_record_class
    Identity::Infrastructure::Persistence::PlatformRootRecoveryMaterialRecord
  end

  def event_record_class
    Platform::Administration::Infrastructure::Persistence::EventRecord
  end
end
