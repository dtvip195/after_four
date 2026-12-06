require "securerandom"

class WorkforceAccountRecovery
  Result = Workforce::Application::AccessInvitationResult

  def initialize(workforce_identity: IdentityAdministrationComposition.workforce_gateway,
    audit_log: PlatformAdministrationAuditLog.new)
    @workforce_identity = workforce_identity
    @audit_log = audit_log
  end

  def call(token:, password:, password_confirmation:)
    user = workforce_identity.complete_recovery(
      token:,
      password:,
      password_confirmation:
    )
    return Result.failure("recovery_invalid") unless user

    now = Time.current
    audit_log.append!(
      actor_type: "system",
      action: "owner.workforce.recovery_completed",
      target_type: "workforce_user",
      target_id: user.id,
      outcome: "succeeded",
      correlation_id: SecureRandom.uuid,
      policy_version: "owner-administration-v1",
      metadata: { organization_id: user.organization_id },
      occurred_at: now,
      recorded_at: now
    )
    Result.success(user_id: user.id, organization_id: user.organization_id)
  end


  private

  attr_reader :workforce_identity, :audit_log
end
