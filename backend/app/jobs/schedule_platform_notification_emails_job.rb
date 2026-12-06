class SchedulePlatformNotificationEmailsJob < ApplicationJob
  BATCH_SIZE = 100

  queue_as :default

  def perform
    PlatformRootSecurityNotificationRelay.new.call(limit: BATCH_SIZE)
    OwnerSecurityNotificationRelay.new.call(limit: BATCH_SIZE)
    WorkforceSecurityNotificationRelay.new.call(limit: BATCH_SIZE)
    return unless PlatformNotificationsComposition.delivery_enabled?

    PlatformNotificationsComposition.scheduler.call(limit: BATCH_SIZE).each do |delivery_id|
      DispatchPlatformNotificationEmailJob.perform_later(delivery_id)
    end
  end
end
