module BusinessActionAssuranceTestSupport
  def action_intent(resource_type:, resource_reference:, decision:, attributes: {})
    Identity::Application::Contracts::BusinessActionIntent.new(
      resource_type:,
      resource_reference:,
      approval_decision: decision,
      attributes:
    )
  end

  def grant_action_assurance(
    user:, branch:, action_code:, intent:, evaluated_at: Time.now.utc, session_id: nil
  )
    sessions = Identity::Infrastructure::Persistence::AuthenticationSessionRecord
      .where(user_id: user.id, revoked_at: nil)
    session = if session_id
      sessions.find(session_id)
    else
      sessions.order(created_at: :desc, id: :desc).first!
    end
    credential = Identity::Infrastructure::Persistence::BusinessWebauthnCredentialRecord
      .find_or_create_by!(user_id: user.id, revoked_at: nil) do |record|
        record.credential_id = SecureRandom.urlsafe_base64(32)
        record.public_key = "test-only-public-key"
        record.sign_count = 0
        record.nickname = "Test-only authenticator"
        record.transports = [ "internal" ]
      end
    ceremony = Identity::Infrastructure::Persistence::BusinessWebauthnCeremonyRecord.create!(
      user_id: user.id,
      session_id: session.id,
      organization_id: user.organization_id,
      branch_id: branch.id,
      purpose: "action_step_up",
      action_code:,
      resource_type: intent.resource_type,
      resource_reference: intent.resource_reference,
      approval_decision: intent.approval_decision,
      intent_digest: intent.digest,
      challenge: SecureRandom.urlsafe_base64(32),
      expires_at: evaluated_at + 2.minutes,
      verification_started_at: evaluated_at - 1.second,
      consumed_at: evaluated_at,
      outcome: "succeeded",
      created_at: evaluated_at - 2.seconds,
      updated_at: evaluated_at
    )
    assurance = Identity::Infrastructure::Persistence::BusinessActionAssuranceRecord.create!(
      ceremony_id: ceremony.id,
      credential_id: credential.id,
      user_id: user.id,
      session_id: session.id,
      organization_id: user.organization_id,
      branch_id: branch.id,
      action_code:,
      resource_type: intent.resource_type,
      resource_reference: intent.resource_reference,
      approval_decision: intent.approval_decision,
      intent_digest: intent.digest,
      verified_at: evaluated_at,
      expires_at: evaluated_at + 2.minutes
    )
    { "X-Action-Assurance" => assurance.id }
  end
end
