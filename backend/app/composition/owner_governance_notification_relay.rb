class OwnerGovernanceNotificationRelay
  include Identity::Application::Ports::OwnerGovernanceNotifications

  def initialize(publisher: PlatformNotificationPublisher.new)
    @publisher = publisher
  end

  def publish_resolution(proposal:, event:, participants:, invitation:, token:, title:, body:)
    notification_ids = participants.map do |owner|
      publisher.owner_administration_event(
        owner:,
        source_event_key: "platform-event:#{event.id}",
        event_type: event.action,
        title:,
        body:,
        event_reference: proposal.id,
        occurred_at: event.occurred_at,
        severity: %w[remove emergency_suspend].include?(proposal.action) ? "critical" : "important"
      ).notification_id
    end
    if proposal.root_countersign_required || proposal.action == "add"
      notification_ids << publisher.root_administration_event(
        source_event_key: "platform-event:#{event.id}",
        event_type: event.action,
        title:,
        body:,
        event_reference: proposal.id,
        occurred_at: event.occurred_at,
        severity: proposal.root_countersign_required ? "critical" : "important",
        action_path: "/platform/administration/owners"
      ).notification_id
    end
    if invitation && token
      notification_ids << publisher.owner_invitation(
        invitation:,
        token:,
        source_event_key: "platform-event:#{event.id}:invitation"
      ).notification_id
    end
    notification_ids
  end

  private

  attr_reader :publisher
end
