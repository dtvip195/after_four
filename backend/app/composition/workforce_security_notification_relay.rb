class WorkforceSecurityNotificationRelay
  ACTIONS = %w[
    owner.workforce.invitation_accepted
    owner.workforce.recovery_completed
  ].freeze

  def initialize(publisher: PlatformNotificationPublisher.new,
    audit_trail: PlatformAdministrationPersistenceComposition.audit_trail,
    workforce_identity: IdentityAdministrationComposition.workforce_gateway,
    publication_status: PlatformNotificationsComposition.publication_status)
    @publisher = publisher
    @audit_trail = audit_trail
    @workforce_identity = workforce_identity
    @publication_status = publication_status
  end

  def call(limit: 100)
    events = unpublished_events(limit:)
    events.count do |event|
      user = user_for(event)
      copy = copy_for(event)
      user && copy && publisher.workforce_account_event(
        user:,
        source_event_key: "platform-event:#{event.id}",
        event_type: event.action,
        **copy
      ).present?
    end
  end

  private

  attr_reader :publisher, :audit_trail, :workforce_identity, :publication_status

  def unpublished_events(limit:)
    maximum = [ [ Integer(limit), 1 ].max, 100 ].min
    audit_trail.actions(actions: ACTIONS, limit: [ maximum * 10, 1_000 ].min)
      .reject do |event|
        publication_status.published?(source_event_key: "platform-event:#{event.id}")
      end.first(maximum)
  end

  def user_for(event)
    user_id = if event.action == "owner.workforce.invitation_accepted"
      event.metadata.to_h["created_user_id"]
    else
      event.target_id
    end
    workforce_identity.user(id: user_id)
  end

  def copy_for(event)
    case event.action
    when "owner.workforce.invitation_accepted"
      {
        title: "Workforce account activated",
        body: "Your workforce invitation was accepted and the account is now active."
      }
    when "owner.workforce.recovery_completed"
      {
        title: "Workforce account recovery completed",
        body: "Your workforce account recovery completed and the prior credential is no longer valid.",
        severity: "critical"
      }
    end
  end
end
