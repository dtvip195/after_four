require "rails_helper"
require "webauthn/fake_client"

RSpec.describe Identity::Infrastructure::Adapters::WebauthnBusinessAuthentication do
  self.use_transactional_tests = false

  let(:now) { Time.now.utc.change(usec: 0) }
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization:) }
  let(:branch) { create(:branch_record, brand:) }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:user) { create(:identity_user_record, organization_id: organization.id, username: "webauthn-#{SecureRandom.hex(4)}") }
  let!(:role) do
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: user.id,
      organization_id: organization.id,
      role_code: "owner",
      effective_from: now - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
  end
  let(:session) do
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
      user_id: user.id,
      secret_verifier_digest: "a" * 64,
      csrf_verifier_digest: "b" * 64,
      authenticated_at: now - 1.minute,
      last_seen_at: now,
      idle_expires_at: now + 30.minutes,
      absolute_expires_at: now + 12.hours
    )
  end
  let(:context) do
    actor = Identity::Application::Contracts::AuthenticatedActor.new(
      user_id: user.id,
      organization_id: organization.id,
      session_id: session.id
    )
    Identity::Application::Contracts::TrustedAuthorizationContext
      .__send__(:issue_from_verified_actor, actor)
  end
  let(:client) do
    WebAuthn::FakeClient.new(
      "http://localhost:5173",
      authenticator: WebAuthn::FakeAuthenticator.new
    )
  end
  let(:branch_eligibility) do
    Class.new do
      include Identity::Application::Ports::BusinessAuthenticationBranchEligibility

      def active?(branch_id:, organization_id:)
        Organization::Infrastructure::Persistence::BranchRecord.exists?(
          id: branch_id,
          organization_id: organization_id,
          platform_status: "active"
        )
      end
    end.new
  end
  let(:service) { described_class.new(branch_eligibility:, clock: -> { now }) }

  it "registers a business authenticator and creates Session MFA without exposing credential secrets" do
    result = register_credential

    expect(result).to be_success
    credential = Identity::Infrastructure::Persistence::BusinessWebauthnCredentialRecord
      .find(result.payload.fetch(:credential_id))
    expect(credential).to have_attributes(user_id: user.id, revoked_at: nil, nickname: "Work key")
    assurance = Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.find_by!(
      user_id: user.id,
      session_id: session.id,
      action_code: Identity::Application::Contracts::SessionMfaAssuranceEvidence::SESSION_ACTION_CODE
    )
    expect(assurance).to have_attributes(branch_id: nil, invalidated_at: nil)
    event = Identity::Infrastructure::Persistence::BusinessAuthenticationEventRecord
      .find_by!(action: "identity.business.webauthn.registered")
    expect(event.metadata).not_to have_key("public_key")
  end

  it "issues and verifies one-time action evidence bound to the canonical intent" do
    register_credential
    intent = Identity::Application::Contracts::BusinessActionIntent.new(
      resource_type: "payment_refund",
      resource_reference: SecureRandom.uuid,
      approval_decision: "approve",
      attributes: { "order_id" => SecureRandom.uuid }
    )
    options = service.call(operation: :action_options, input: {
      context:, branch_id: branch.id,
      action_code: "pos.payments.refund.approve", intent:
    })
    expect(options).to be_success

    verified = service.call(operation: :action_verify, input: {
      context:, branch_id: branch.id,
      action_code: "pos.payments.refund.approve", intent:,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: assertion(options.payload.fetch(:public_key))
    })
    expect(verified).to be_success
    evidence = Identity::Infrastructure::Persistence::BusinessActionAssuranceRecord
      .find(verified.payload.fetch(:assurance_id))
    expect(evidence).to have_attributes(
      user_id: user.id,
      session_id: session.id,
      branch_id: branch.id,
      intent_digest: intent.digest,
      consumed_at: nil
    )

    replay = service.call(operation: :action_verify, input: {
      context:, branch_id: branch.id,
      action_code: "pos.payments.refund.approve", intent:,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: assertion(options.payload.fetch(:public_key))
    })
    expect(replay).not_to be_success
    expect(
      Identity::Infrastructure::Persistence::BusinessActionAssuranceRecord
        .where(ceremony_id: options.payload.fetch(:ceremony_id)).count
    ).to eq(1)
  end

  it "authenticates with the enrolled passkey and creates a new Session MFA-bound session" do
    register_credential
    options = service.call(operation: :authentication_options, input: {
      organization_id: organization.id,
      username: user.username,
      branch_id: branch.id
    })
    expect(options).to be_success

    result = service.call(operation: :authentication_verify, input: {
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: assertion(options.payload.fetch(:public_key))
    })

    expect(result).to be_success
    expect(result.payload).to include(user_id: user.id, organization_id: organization.id)
    expect(result.payload.fetch(:cookie_value)).to match(/\A[0-9a-f-]{36}\.[A-Za-z0-9_-]+\z/)
    new_session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord
      .find(result.payload.fetch(:session_id))
    expect(new_session).to have_attributes(user_id: user.id, revoked_at: nil)
    expect(Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord).to exist(
      user_id: user.id,
      session_id: new_session.id,
      action_code: Identity::Application::Contracts::SessionMfaAssuranceEvidence::SESSION_ACTION_CODE
    )
  end

  it "fails closed after suspension and never creates a new session or action evidence" do
    register_credential
    assurance_count = Identity::Infrastructure::Persistence::BusinessActionAssuranceRecord.count
    user.update!(status: "suspended")

    expect(service.call(operation: :authentication_options, input: {
      organization_id: organization.id, username: user.username, branch_id: branch.id
    })).not_to be_success
    expect(service.call(operation: :action_options, input: {
      context:, branch_id: branch.id,
      action_code: "pos.payments.refund.approve",
      intent: Identity::Application::Contracts::BusinessActionIntent.new(
        resource_type: "payment_refund", resource_reference: SecureRandom.uuid,
        approval_decision: "approve", attributes: { "order_id" => SecureRandom.uuid }
      )
    })).not_to be_success
    expect(Identity::Infrastructure::Persistence::BusinessActionAssuranceRecord.count)
      .to eq(assurance_count)
  end

  def register_credential
    options = service.call(operation: :registration_options, input: { context:, branch_id: branch.id })
    expect(options).to be_success
    public_key = options.payload.fetch(:public_key)
    credential = client.create(
      challenge: public_key.fetch("challenge") { public_key.fetch(:challenge) },
      user_verified: true
    )
    service.registration_verify(**{
      context:,
      branch_id: branch.id,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential:,
      nickname: "Work key",
      transports: [ "internal" ],
      authenticator_attachment: "platform"
    })
  end

  def assertion(public_key)
    client.get(
      challenge: public_key.fetch("challenge") { public_key.fetch(:challenge) },
      user_verified: true
    )
  end
end
