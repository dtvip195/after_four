class OwnerInitialInvitationNotificationRelay
  include Identity::Application::Ports::OwnerInvitationNotifications

  def initialize(publisher: PlatformNotificationPublisher.new)
    @publisher = publisher
  end

  def deliver(invitation:, token:, event:)
    publisher.owner_invitation(
      invitation:,
      token:,
      source_event_key: "platform-event:#{event.id}:initial-owner"
    )
  end

  private

  attr_reader :publisher
end
