require "digest"
require "securerandom"

class WorkforceAccessInvitationAcceptance
  include Workforce::Application::Ports::AccessInvitationAcceptance

  def initialize(audit_log: PlatformAdministrationAuditLog.new,
    workforce_access: WorkforceAdministrationComposition.gateway,
    workforce_identity: IdentityAdministrationComposition.workforce_gateway,
    governance_repository: IdentityAdministrationComposition.governance_repository,
    transaction_boundary: PlatformAdministrationPersistenceComposition.transaction_boundary)
    @audit_log = audit_log
    @workforce_access = workforce_access
    @workforce_identity = workforce_identity
    @governance_repository = governance_repository
    @transaction_boundary = transaction_boundary
  end

  def accept(token:, password:, password_confirmation:)
    user = transaction_boundary.call do
      now = Time.current
      invitation = workforce_access.invitation_by_token_digest(
        token_digest: Digest::SHA256.hexdigest(token.to_s),
        active_at: now,
        lock: true
      ) || raise(KeyError, "workforce invitation invalid")
      membership = governance_repository.membership(
        id: invitation.invited_by_membership_id,
        brand_id: invitation.brand_id,
        statuses: "active",
        lock: true
      ) || raise(KeyError, "inviting Owner membership inactive")
      employee_id = workforce_access.create_employee(
        organization_id: invitation.organization_id
      )
      provisioned = workforce_identity.create_invited_identity(
        organization_id: invitation.organization_id,
        brand_id: invitation.brand_id,
        branch_id: invitation.branch_id,
        role_code: invitation.role_code,
        username: invitation.username,
        email: invitation.email,
        password:,
        password_confirmation:,
        employee_id:,
        owner_membership_id: membership.id,
        now:
      )
      workforce_access.create_primary_assignment(
        organization_id: invitation.organization_id,
        brand_id: invitation.brand_id,
        employee_id:,
        branch_id: invitation.branch_id,
        owner_membership_id: membership.id,
        now:
      )
      workforce_access.accept_invitation(
        id: invitation.id,
        user_id: provisioned.user.id,
        role_assignment_id: provisioned.role_assignment_id,
        now:
      )
      audit_log.append!(
        actor_type: "system", action: "owner.workforce.invitation_accepted",
        target_type: "workforce_access_invitation", target_id: invitation.id,
        outcome: "succeeded", correlation_id: SecureRandom.uuid,
        policy_version: "owner-administration-v1",
        metadata: { brand_id: invitation.brand_id, organization_id: invitation.organization_id,
                    branch_id: invitation.branch_id, created_user_id: provisioned.user.id },
        occurred_at: now, recorded_at: now
      )
      provisioned.user
    end
    { user_id: user.id, organization_id: user.organization_id, username: user.username }
  rescue KeyError, Platform::Administration::Application::Ports::TransactionBoundary::NotFound
    raise Workforce::Application::Ports::AccessInvitationAcceptance::InvalidInvitation
  rescue Platform::Administration::Application::Ports::TransactionBoundary::InvalidInput,
    Platform::Administration::Application::Ports::TransactionBoundary::Conflict
    raise Workforce::Application::Ports::AccessInvitationAcceptance::AcceptanceFailed
  end

  private

  attr_reader :audit_log, :workforce_access, :workforce_identity,
    :governance_repository, :transaction_boundary
end
