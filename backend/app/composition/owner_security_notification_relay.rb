class OwnerSecurityNotificationRelay
  ACTIONS = %w[
    platform.owner.invitation.accepted
    platform.owner.factor.registered
    platform.owner.factor.revoked
    platform.owner.recovery.completed
    platform.owner.identity_updated
  ].freeze

  def initialize(publisher: PlatformNotificationPublisher.new,
    audit_trail: PlatformAdministrationPersistenceComposition.audit_trail,
    identity_gateway: IdentityAdministrationComposition.gateway,
    publication_status: PlatformNotificationsComposition.publication_status)
    @publisher = publisher
    @audit_trail = audit_trail
    @identity_gateway = identity_gateway
    @publication_status = publication_status
  end

  def call(limit: 100)
    events = unpublished_events(limit:)
    events.count do |event|
      owner = owner_for(event)
      copy = copy_for(event)
      owner && copy && publisher.owner_security_event(owner:, event:, **copy).present?
    end
  end

  private

  attr_reader :publisher, :audit_trail, :identity_gateway, :publication_status

  def unpublished_events(limit:)
    maximum = [ [ Integer(limit), 1 ].max, 100 ].min
    audit_trail.actions(actions: ACTIONS, limit: [ maximum * 10, 1_000 ].min)
      .reject do |event|
        publication_status.published?(source_event_key: "platform-event:#{event.id}")
      end.first(maximum)
  end

  def owner_for(event)
    owner_id = event.action == "platform.owner.identity_updated" ? event.target_id : event.actor_id
    identity_gateway.owner_identity(id: owner_id)
  end

  def copy_for(event)
    case event.action
    when "platform.owner.invitation.accepted"
      { title: I18n.t("notifications.success.owner_invitation_accepted_title"), body: I18n.t("notifications.success.owner_invitation_accepted_body") }
    when "platform.owner.factor.registered"
      { title: I18n.t("notifications.success.owner_factor_added_title"), body: I18n.t("notifications.success.owner_factor_added_body") }
    when "platform.owner.factor.revoked"
      { title: I18n.t("notifications.success.owner_factor_revoked_title"), body: I18n.t("notifications.success.owner_factor_revoked_body"), severity: "critical" }
    when "platform.owner.recovery.completed"
      { title: I18n.t("notifications.success.owner_recovery_completed_title"), body: I18n.t("notifications.success.owner_recovery_completed_body"), severity: "critical" }
    when "platform.owner.identity_updated"
      { title: I18n.t("notifications.success.owner_identity_updated_title"), body: I18n.t("notifications.success.owner_identity_updated_body"), severity: "critical" }
    end
  end
end
