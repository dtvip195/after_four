require "digest"
require "securerandom"
require "uri"

class DelegatedWorkforceInvitationProvisioning
  Result = Workforce::Application::AccessInvitationResult
  def initialize(notification_publisher: PlatformNotificationPublisher.new,
    workforce_access: WorkforceAdministrationComposition.gateway,
    workforce_identity: IdentityAdministrationComposition.workforce_gateway,
    governance_repository: IdentityAdministrationComposition.governance_repository,
    transaction_boundary: PlatformAdministrationPersistenceComposition.transaction_boundary,
    audit_log: PlatformAdministrationAuditLog.new)
    @notification_publisher = notification_publisher
    @workforce_access = workforce_access
    @workforce_identity = workforce_identity
    @governance_repository = governance_repository
    @transaction_boundary = transaction_boundary
    @audit_log = audit_log
  end

  def call(context:, delegation_id:, email:, username:)
    unless Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(context)
      return Result.failure("authentication_required")
    end

    raw_token = SecureRandom.urlsafe_base64(32)
    invitation = transaction_boundary.call do
      now = Time.current
      delegation = workforce_access.delegation(
        id: delegation_id,
        manager_user_id: context.user_id,
        organization_id: context.organization_id,
        active_at: now,
        lock: true
      ) || raise(KeyError, "delegation invalid")
      membership = governance_repository.membership(
        id: delegation.granted_by_membership_id,
        brand_id: delegation.brand_id,
        statuses: "active",
        lock: true
      ) || raise(KeyError, "granting Owner membership inactive")
      unless workforce_identity.active_manager?(
        user_id: context.user_id,
        organization_id: delegation.organization_id,
        brand_id: delegation.brand_id,
        branch_id: delegation.branch_id,
        now:
      )
        raise KeyError, "Manager role inactive"
      end

      record = workforce_access.create_invitation(attributes: {
        brand_id: delegation.brand_id,
        organization_id: delegation.organization_id,
        branch_id: delegation.branch_id,
        invited_by_membership_id: membership.id,
        issued_by_user_id: context.user_id,
        invitation_delegation_id: delegation.id,
        role_code: "staff",
        email: required_email(email),
        username: required_text(username, 100),
        token_digest: Digest::SHA256.hexdigest(raw_token),
        status: "pending",
        expires_at: 72.hours.from_now
      })
      event = audit_log.append!(
        actor_type: "workforce_user",
        actor_id: context.user_id,
        session_id: context.session_id,
        action: "manager.workforce.invitation_created",
        target_type: "workforce_access_invitation",
        target_id: record.id,
        outcome: "succeeded",
        correlation_id: SecureRandom.uuid,
        policy_version: "workforce-delegation-v1",
        metadata: {
          brand_id: delegation.brand_id,
          organization_id: delegation.organization_id,
          branch_id: delegation.branch_id,
          delegation_id: delegation.id,
          role_code: "staff"
        },
        occurred_at: now,
        recorded_at: now
      )
      notification_publisher.workforce_invitation(
        invitation: record,
        token: raw_token,
        source_event_key: "platform-event:#{event.id}"
      )
      record
    end
    Result.success(
      invitation: {
        id: invitation.id,
        brand_id: invitation.brand_id,
        organization_id: invitation.organization_id,
        branch_id: invitation.branch_id,
        role_code: invitation.role_code,
        email: invitation.email,
        username: invitation.username,
        status: invitation.status,
        expires_at: invitation.expires_at
      },
      delivery_token: raw_token
    )
  rescue KeyError, Platform::Administration::Application::Ports::TransactionBoundary::NotFound
    Result.failure("delegation_invalid")
  rescue Platform::Administration::Application::Ports::TransactionBoundary::InvalidInput,
    Platform::Administration::Application::Ports::TransactionBoundary::Conflict, ArgumentError
    Result.failure("invitation_invalid")
  rescue Platform::Notifications::Application::Errors::DeliveryUnavailable
    Result.failure("dependency_unavailable")
  end

  private

  attr_reader :notification_publisher, :workforce_access, :workforce_identity,
    :governance_repository, :transaction_boundary, :audit_log

  def required_text(value, maximum)
    text = value.to_s.strip
    raise ArgumentError if text.empty? || text.length > maximum

    text
  end

  def required_email(value)
    email = required_text(value, 254).downcase
    raise ArgumentError unless URI::MailTo::EMAIL_REGEXP.match?(email)

    email
  end
end
