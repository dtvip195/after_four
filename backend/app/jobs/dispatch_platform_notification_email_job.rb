class DispatchPlatformNotificationEmailJob < ApplicationJob
  queue_as :default

  def perform(delivery_id)
    return unless PlatformNotificationsComposition.delivery_enabled?

    outcome = PlatformNotificationsComposition.dispatcher.call(delivery_id:)
    return if %i[submitted not_due].include?(outcome)

    Rails.logger.warn({
      event: "platform_notification_delivery_deferred",
      delivery_id:,
      outcome:
    }.to_json)
  end
end
