require "rails_helper"
require "webauthn/fake_client"

RSpec.describe Identity::Infrastructure::Adapters::PostgresqlWebauthnBusinessAuthentication do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization:) }
  let(:branch) { create(:branch_record, brand:) }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:user) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      username: "postgresql-webauthn-#{SecureRandom.hex(4)}"
    )
  end
  let!(:role) do
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: user.id,
      organization_id: organization.id,
      role_code: "owner",
      effective_from: 1.hour.ago,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
  end
  let(:session) do
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
      user_id: user.id,
      secret_verifier_digest: "a" * 64,
      csrf_verifier_digest: "b" * 64,
      authenticated_at: 1.minute.ago,
      last_seen_at: Time.current,
      idle_expires_at: 30.minutes.from_now,
      absolute_expires_at: 12.hours.from_now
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
  let(:service) { described_class.new }

  it "completes registration, one-time action step-up, and passwordless authentication through functions" do
    authenticated_context = service.__send__(
      :authenticated_context,
      context:,
      branch_id: branch.id,
      mode: "registration",
      new_user_handle: WebAuthn.generate_user_handle
    )
    expect(authenticated_context).to include(
      "user_id" => user.id,
      "organization_id" => organization.id
    )
    expect(JSON.parse(authenticated_context.fetch("credential_ids"))).to eq([])

    registration_options = service.call(operation: :registration_options, input: {
      context:,
      branch_id: branch.id
    })
    expect(registration_options).to be_success
    public_key = registration_options.payload.fetch(:public_key)
    registration = service.call(operation: :registration_verify, input: {
      context:,
      branch_id: branch.id,
      ceremony_id: registration_options.payload.fetch(:ceremony_id),
      credential: client.create(
        challenge: public_key.fetch("challenge") { public_key.fetch(:challenge) },
        user_verified: true
      ),
      nickname: "Function-only passkey",
      transports: [ "internal" ],
      authenticator_attachment: "platform"
    })
    expect(registration).to be_success

    intent = Identity::Application::Contracts::BusinessActionIntent.new(
      resource_type: "payment_refund",
      resource_reference: SecureRandom.uuid,
      approval_decision: "approve",
      attributes: { "amount" => "120000", "order_id" => SecureRandom.uuid }
    )
    action_options = service.call(operation: :action_options, input: {
      context:,
      branch_id: branch.id,
      action_code: "pos.payments.refund.approve",
      intent:
    })
    expect(action_options).to be_success
    action_public_key = action_options.payload.fetch(:public_key)
    action_input = {
      context:,
      branch_id: branch.id,
      action_code: "pos.payments.refund.approve",
      intent:,
      ceremony_id: action_options.payload.fetch(:ceremony_id),
      credential: client.get(
        challenge: action_public_key.fetch("challenge") { action_public_key.fetch(:challenge) },
        user_verified: true
      )
    }
    action = service.call(operation: :action_verify, input: action_input)
    expect(action).to be_success
    expect(service.call(operation: :action_verify, input: action_input)).not_to be_success

    authentication_options = service.call(operation: :authentication_options, input: {
      organization_id: organization.id,
      username: user.username,
      branch_id: branch.id
    })
    expect(authentication_options).to be_success
    authentication_public_key = authentication_options.payload.fetch(:public_key)
    authenticated = service.call(operation: :authentication_verify, input: {
      ceremony_id: authentication_options.payload.fetch(:ceremony_id),
      credential: client.get(
        challenge: authentication_public_key.fetch("challenge") {
          authentication_public_key.fetch(:challenge)
        },
        user_verified: true
      )
    })
    expect(authenticated).to be_success
    expect(authenticated.payload).to include(
      user_id: user.id,
      organization_id: organization.id
    )
    expect(Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord).to exist(
      user_id: user.id,
      session_id: authenticated.payload.fetch(:session_id),
      action_code: "identity.session.mfa"
    )
  end
end
