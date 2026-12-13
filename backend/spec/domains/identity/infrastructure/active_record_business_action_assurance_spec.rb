require "rails_helper"

RSpec.describe Identity::Infrastructure::Adapters::ActiveRecordBusinessActionAssurance do
  self.use_transactional_tests = false

  let(:now) { Time.now.utc.change(usec: 0) }
  let(:verified_at) { now }
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization:) }
  let(:branch) { create(:branch_record, brand:) }
  let(:user) { create(:identity_user_record, organization_id: organization.id) }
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
  let(:intent) do
    Identity::Application::Contracts::BusinessActionIntent.new(
      resource_type: "payment_refund",
      resource_reference: SecureRandom.uuid,
      approval_decision: "execute",
      attributes: { "order_id" => SecureRandom.uuid, "amount" => "120000" }
    )
  end
  let(:credential) do
    Identity::Infrastructure::Persistence::BusinessWebauthnCredentialRecord.create!(
      user_id: user.id,
      credential_id: SecureRandom.urlsafe_base64(32),
      public_key: "disposable-public-key",
      sign_count: 0,
      nickname: "Disposable authenticator",
      transports: [ "internal" ]
    )
  end
  let(:ceremony) do
    Identity::Infrastructure::Persistence::BusinessWebauthnCeremonyRecord.create!(
      user_id: user.id,
      session_id: session.id,
      organization_id: organization.id,
      branch_id: branch.id,
      purpose: "action_step_up",
      action_code: "pos.payments.refund.execute",
      resource_type: intent.resource_type,
      resource_reference: intent.resource_reference,
      approval_decision: intent.approval_decision,
      intent_digest: intent.digest,
      challenge: SecureRandom.urlsafe_base64(32),
      expires_at: now + 2.minutes,
      verification_started_at: now - 1.second,
      consumed_at: now,
      outcome: "succeeded",
      created_at: now - 2.seconds,
      updated_at: now
    )
  end
  let(:assurance) do
    Identity::Infrastructure::Persistence::BusinessActionAssuranceRecord.create!(
      ceremony_id: ceremony.id,
      credential_id: credential.id,
      user_id: user.id,
      session_id: session.id,
      organization_id: organization.id,
      branch_id: branch.id,
      action_code: "pos.payments.refund.execute",
      resource_type: intent.resource_type,
      resource_reference: intent.resource_reference,
      approval_decision: intent.approval_decision,
      intent_digest: intent.digest,
      verified_at: verified_at,
      expires_at: now + 2.minutes
    )
  end

  def consume(overrides = {})
    described_class.new.consume(**{
      assurance_id: assurance.id,
      user_id: user.id,
      session_id: session.id,
      organization_id: organization.id,
      branch_id: branch.id,
      action_code: "pos.payments.refund.execute",
      intent:,
      consumption_reference: SecureRandom.uuid,
      evaluated_at: now + 1.second
    }.merge(overrides))
  end

  it "consumes exact action evidence once and appends immutable audit evidence" do
    result = consume

    expect(result).to be_consumed
    expect(assurance.reload).to have_attributes(consumed_at: be_present, consumption_reference: be_present)
    event = Identity::Infrastructure::Persistence::BusinessAuthenticationEventRecord
      .find_by!(target_reference: assurance.id, action: "identity.business.action_assurance.consumed")
    expect(event).to have_attributes(user_id: user.id, session_id: session.id, outcome: "consumed")
    expect(consume).to be_insufficient
  end

  context "when verification and consumption occur within the same second" do
    let(:verified_at) { now + 0.75.seconds }

    it "preserves the subsecond verification ordering" do
      result = consume(evaluated_at: now + 0.9.seconds)

      expect(result).to be_consumed
      expect(assurance.reload.consumed_at).to be_within(0.000_001).of(now + 0.9.seconds)
    end
  end

  it "rejects expired evidence and evidence for another user, session, Branch, or action" do
    expect(consume(evaluated_at: now + 3.minutes)).to be_insufficient
    expect(consume(user_id: SecureRandom.uuid)).to be_insufficient
    expect(consume(session_id: SecureRandom.uuid)).to be_insufficient
    expect(consume(branch_id: SecureRandom.uuid)).to be_insufficient
    expect(consume(action_code: "pos.payments.refund.approve")).to be_insufficient
  end

  it "rejects another Order, Refund, decision, or changed amount" do
    mismatches = [
      Identity::Application::Contracts::BusinessActionIntent.new(
        resource_type: intent.resource_type, resource_reference: intent.resource_reference,
        approval_decision: intent.approval_decision,
        attributes: intent.attributes.merge("order_id" => SecureRandom.uuid)
      ),
      Identity::Application::Contracts::BusinessActionIntent.new(
        resource_type: intent.resource_type, resource_reference: SecureRandom.uuid,
        approval_decision: intent.approval_decision, attributes: intent.attributes
      ),
      Identity::Application::Contracts::BusinessActionIntent.new(
        resource_type: intent.resource_type, resource_reference: intent.resource_reference,
        approval_decision: "record_failure", attributes: intent.attributes
      ),
      Identity::Application::Contracts::BusinessActionIntent.new(
        resource_type: intent.resource_type, resource_reference: intent.resource_reference,
        approval_decision: intent.approval_decision,
        attributes: intent.attributes.merge("amount" => "120001")
      )
    ]

    expect(mismatches.map { |candidate| consume(intent: candidate).status }).to all(eq(:insufficient))
  end

  it "rejects a revoked session and remains bound across session replacement" do
    session.update!(revoked_at: now, revocation_reason: "replaced")
    expect(consume).to be_insufficient

    replacement = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
      user_id: user.id,
      secret_verifier_digest: "c" * 64,
      csrf_verifier_digest: "d" * 64,
      authenticated_at: now,
      last_seen_at: now,
      idle_expires_at: now + 30.minutes,
      absolute_expires_at: now + 12.hours
    )
    expect(consume(session_id: replacement.id)).to be_insufficient
  end

  it "allows only one of two concurrent consumers" do
    assurance
    gate = Queue.new
    results = 2.times.map do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          gate.pop
          consume
        end
      end
    end
    2.times { gate << true }

    expect(results.map(&:value).map(&:status).sort).to eq(%i[consumed insufficient])
  end
end
