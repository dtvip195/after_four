module PlatformNotificationsComposition
  module_function

  def store
    Platform::Notifications::Infrastructure::ActiveRecordNotificationStore.new
  end

  def publisher
    Platform::Notifications::Application::PublishNotification.new(store: store)
  end

  def inbox
    Platform::Notifications::Application::ReadInbox.new(store: store)
  end

  def reader
    Platform::Notifications::Application::MarkNotificationRead.new(store: store)
  end

  def scheduler
    Platform::Notifications::Application::ScheduleEmailDeliveries.new(store: store)
  end

  def dispatcher
    Platform::Notifications::Application::DispatchEmailDelivery.new(
      store: store,
      provider: Platform::Notifications::Infrastructure::ResendEmailProvider.new
    )
  end

  def delivery_health
    Platform::Notifications::Application::InspectDeliveryHealth.new(store: store)
  end

  def publication_status
    Platform::Notifications::Application::InspectPublication.new(store: store)
  end

  def webhook_processor
    Platform::Notifications::Application::ProcessProviderWebhook.new(
      verifier: Platform::Notifications::Infrastructure::ResendWebhookVerifier.new,
      store: store
    )
  end

  def delivery_enabled?
    Platform::NotificationEmailConfiguration.new.enabled?
  end
end
