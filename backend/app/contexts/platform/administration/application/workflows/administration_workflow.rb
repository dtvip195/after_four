require "digest"
require "securerandom"
require "uri"

class Platform::Administration::Application::Workflows::AdministrationWorkflow
  include DirectoryOperations
  include SupportAccessOperations

  Error = Platform::Administration::Application::Errors
  POLICY_VERSION = "platform-administration-v2"
  ROOT_AUTHENTICATION_POLICY_VERSION = "root-pin-totp-v1"

  def initialize(notification_publisher:, notification_health:, directory:, identity_gateway:,
    support_access:, audit_trail:, target_directory:, transaction_boundary:,
    runtime_configuration:, brand_role_provisioner:)
    @notification_publisher = notification_publisher
    @notification_health = notification_health
    @directory = directory
    @identity_gateway = identity_gateway
    @support_access = support_access
    @audit_trail = audit_trail
    @target_directory = target_directory
    @transaction_boundary = transaction_boundary
    @runtime_configuration = runtime_configuration
    @brand_role_provisioner = brand_role_provisioner
  end

  def call(operation:, context:, input:)
    public_send(operation, context:, **input)
  rescue Platform::Administration::Application::Ports::TransactionBoundary::NotFound, KeyError
    raise Error::NotFound
  rescue Platform::Administration::Application::Ports::TransactionBoundary::Conflict
    raise Error::Conflict
  rescue Platform::Administration::Application::Ports::TransactionBoundary::InvalidInput
    raise Error::InvalidInput
  rescue Platform::Notifications::Application::Errors::DeliveryUnavailable
    raise Error::DependencyUnavailable
  end

  def security_center(context:)
    root = target_directory.root_identity(id: context.root_identity_id)
    {
      root: {
        id: root.id,
        account_identifier: root.account_identifier,
        display_name: root.display_name,
        status: root.status,
        activated_at: root.activated_at,
        security_version: root.security_version,
        authentication_policy_version: root.authentication_policy_version,
        totp_confirmed_at: root.totp_confirmed_at
      },
      recovery_credentials: root.recovery_credentials.map do |credential|
        {
          purpose: credential.purpose,
          status: credential.status,
          last_used_at: credential.last_used_at,
          revoked_at: credential.revoked_at,
          created_at: credential.created_at
        }
      end,
      sessions: root.sessions.map do |session|
        serialize_root_session(session, current_session_id: context.session_id)
      end
    }
  end

  def revoke_root_session(context:, id:, reason: "revoked_by_platform_root")
    session = transaction_boundary.call do
      record = identity_gateway.revoke_root_session(
        root_identity_id: context.root_identity_id,
        session_id: id,
        reason: required_text(reason, 160),
        now: Time.current
      ) || raise(Error::NotFound)
      append_event!(context:, action: "platform.root.session.revoked",
        target_type: "platform_root_session", target_id: record.id)
      record
    end
    { session: serialize_root_session(session, current_session_id: context.session_id) }
  end

  def list_audit_events(context:, action: nil, actor_type: nil, outcome: nil, limit: 100)
    events = audit_trail.list(
      action: action.presence,
      actor_type: actor_type.presence,
      outcome: outcome.presence,
      limit: [ [ Integer(limit), 1 ].max, 500 ].min
    )
    { events: serialize_events(events) }
  end

  def settings(context:)
    runtime = runtime_configuration.snapshot
    {
      ownership_policy: {
        relationship: "owner_brand_assignment",
        maximum_brands_per_owner: 1,
        equal_owners: true
      },
      authentication: {
        session_idle_seconds: runtime.session_idle_seconds,
        session_absolute_seconds: runtime.session_absolute_seconds,
        step_up_seconds: runtime.step_up_seconds,
        policy_version: ROOT_AUTHENTICATION_POLICY_VERSION,
        normal_login_factors: %w[account_identifier pin totp],
        recovery_credential_count: 2
      }
    }
  end

  def operations(context:)
    runtime = runtime_configuration.snapshot
    notification_snapshot = notification_health.call
    {
      database_time: transaction_boundary.database_time,
      process_role: runtime.process_role,
      expired_support_grants_reconciled: expire_support_grants!,
      notifications: {
        delivery_enabled: runtime.notification_delivery_enabled,
        status_counts: notification_snapshot.status_counts,
        overdue_delivery_count: notification_snapshot.overdue_delivery_count,
        stale_lease_count: notification_snapshot.stale_lease_count,
        orphaned_provider_event_count: notification_snapshot.orphaned_provider_event_count,
        active_suppression_count: notification_snapshot.active_suppression_count,
        oldest_due_at: notification_snapshot.oldest_due_at,
        observed_at: notification_snapshot.observed_at
      }
    }
  end

  private

  attr_reader :notification_publisher, :notification_health, :directory, :identity_gateway,
    :support_access, :audit_trail, :target_directory, :transaction_boundary,
    :runtime_configuration, :brand_role_provisioner

  def append_event!(context:, action:, target_type:, target_id:, outcome: "succeeded", metadata: {})
    audit_trail.append(attributes: {
      actor_type: "platform_root",
      actor_id: context.root_identity_id,
      session_id: context.session_id,
      action:,
      target_type:,
      target_id:,
      outcome:,
      correlation_id: SecureRandom.uuid,
      policy_version: POLICY_VERSION,
      metadata:,
      occurred_at: Time.current,
      recorded_at: Time.current
    })
  end

  def required_text(value, maximum)
    text = value.to_s.strip
    raise Error::InvalidInput if text.empty? || text.length > maximum

    text
  end

  def serialize_root_session(session, current_session_id:)
    {
      id: session.id,
      current: session.id == current_session_id,
      authenticated_at: session.authenticated_at,
      last_seen_at: session.last_seen_at,
      idle_expires_at: session.idle_expires_at,
      absolute_expires_at: session.absolute_expires_at,
      revoked_at: session.revoked_at,
      revocation_reason: session.revocation_reason
    }
  end

  def serialize_events(scope)
    scope.map do |event|
      {
        id: event.id,
        action: event.action,
        actor_type: event.actor_type,
        actor_id: event.actor_id,
        target_type: event.target_type,
        target_id: event.target_id,
        outcome: event.outcome,
        metadata: event.metadata,
        occurred_at: event.occurred_at
      }
    end
  end
end
