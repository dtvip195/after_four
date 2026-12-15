class PlatformRootSecurityNotificationRelay
  ACTIONS = %w[
    platform.root.factor.added
    platform.root.factor.revoked
    platform.root.recovery_material.rotated
    platform.root.recovery.initiated
    platform.root.recovery.approved
    platform.root.recovery.enrollment_authorized
    platform.root.recovery.factor_registered
    platform.root.recovery.cancelled
    platform.root.pin_reset.completed
    platform.root.totp_recovery.completed
    platform.root.session.revoked
  ].freeze

  def initialize(publisher: PlatformNotificationPublisher.new,
    audit_trail: PlatformAdministrationPersistenceComposition.audit_trail,
    publication_status: PlatformNotificationsComposition.publication_status)
    @publisher = publisher
    @audit_trail = audit_trail
    @publication_status = publication_status
  end

  def call(limit: 100)
    maximum = [ [ Integer(limit), 1 ].max, 100 ].min
    events = audit_trail.actions(actions: ACTIONS, limit: [ maximum * 10, 1_000 ].min)
      .reject do |event|
        publication_status.published?(
          source_event_key: "platform-event:#{event.id}",
          recipient_kind: "platform_root",
          recipient_reference: "platform-root"
        )
      end.first(maximum)
    events.count { |event| publisher.root_security(event:).present? }
  end

  private

  attr_reader :publisher, :audit_trail, :publication_status
end
