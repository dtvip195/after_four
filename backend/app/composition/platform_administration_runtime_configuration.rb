class PlatformAdministrationRuntimeConfiguration
  include Platform::Administration::Application::Ports::RuntimeConfiguration

  Settings = Platform::Administration::Application::Contracts::RuntimeSettings

  def snapshot
    Settings.new(
      session_idle_seconds: Rails.configuration.x.platform_auth.session_idle_seconds,
      session_absolute_seconds: Rails.configuration.x.platform_auth.session_absolute_seconds,
      step_up_seconds: Rails.configuration.x.platform_auth.step_up_seconds,
      process_role: ENV.fetch("AFTER_FOUR_PROCESS_ROLE", "combined"),
      notification_delivery_enabled: PlatformNotificationsComposition.delivery_enabled?
    )
  end
end
