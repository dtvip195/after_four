class OwnerIntegrationConfiguration
  include Identity::Application::Ports::IntegrationConfiguration

  Snapshot = Identity::Application::Contracts::IntegrationConfigurationSnapshot

  def initialize(configuration: Platform::NotificationEmailConfiguration.new, environment: ENV)
    @configuration = configuration
    @environment = environment
  end

  def email_status
    role = configuration.process_role
    api_key_observable = %w[combined delivery].include?(role)
    webhook_secret_observable = %w[combined webhook].include?(role)
    Snapshot.new(
      provider: configuration.provider,
      delivery_enabled: configuration.enabled?,
      process_role: role,
      api_key_present: api_key_observable ? environment["RESEND_API_KEY"].to_s.present? : nil,
      api_key_observation: api_key_observable ? "current_process" : "not_observable",
      webhook_signing_secret_present: webhook_secret_observable ?
        environment["RESEND_WEBHOOK_SIGNING_SECRET"].to_s.present? : nil,
      webhook_secret_observation: webhook_secret_observable ?
        "current_process" : "not_observable",
      sender_address_present: environment["PLATFORM_EMAIL_FROM"].to_s.present?,
      provider_domain_verification: "verify_in_resend_control_plane",
      runtime_configuration_valid: valid_configuration?
    )
  end

  private

  attr_reader :configuration, :environment

  def valid_configuration?
    configuration.validate!
    true
  rescue ArgumentError
    false
  end
end
