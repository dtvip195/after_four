require_relative "boot"
require_relative "../lib/platform/background_job_configuration"
require_relative "../lib/platform/cache_configuration"
require_relative "../lib/platform/structured_log_formatter"
require_relative "../lib/platform/payment_window_configuration"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
# require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
require "ipaddr"
# require "action_cable/engine"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Backend
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Persist instants in UTC. Branch-local rendering uses the Branch's IANA
    # timezone at the application boundary.
    config.time_zone = "UTC"
    config.active_record.default_timezone = :utc
    config.active_record.schema_format = :sql
    if Rails.env.production?
      config.active_record.encryption.primary_key = ENV.fetch("ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY")
      config.active_record.encryption.deterministic_key = ENV.fetch("ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY")
      config.active_record.encryption.key_derivation_salt = ENV.fetch("ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT")
    else
      config.active_record.encryption.primary_key = ENV.fetch(
        "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY", "after-four-development-primary-key-2026"
      )
      config.active_record.encryption.deterministic_key = ENV.fetch(
        "ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY", "after-four-development-deterministic-key-2026"
      )
      config.active_record.encryption.key_derivation_salt = ENV.fetch(
        "ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT", "after-four-development-key-derivation-salt-2026"
      )
    end
    config.i18n.available_locales = %i[vi]
    config.i18n.default_locale = :vi
    config.i18n.enforce_available_locales = true
    config.i18n.fallbacks = false

    config.generators do |generators|
      generators.orm :active_record, primary_key_type: :uuid
      generators.test_framework :rspec, fixture: false
      generators.fixture_replacement :factory_bot, dir: "spec/factories"
      generators.system_tests = nil
    end

    background_jobs = Platform::BackgroundJobConfiguration.load
    config.active_job.queue_adapter = background_jobs.adapter
    config.log_tags = [ :request_id ]
    config.log_formatter = Platform::StructuredLogFormatter.new
    config.x.orders.payment_window_seconds = Platform::PaymentWindowConfiguration.load

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true
    config.middleware.use ActionDispatch::Cookies

    if Rails.env.production?
      trusted_proxy_cidrs = ENV.fetch("TRUSTED_PROXY_CIDRS").split(",").map(&:strip).reject(&:empty?)
      raise "TRUSTED_PROXY_CIDRS must identify at least one exact proxy network" if trusted_proxy_cidrs.empty?

      config.action_dispatch.trusted_proxies = trusted_proxy_cidrs.map { |cidr| IPAddr.new(cidr) }
      private_root_proxy_cidrs = ENV.fetch("PRIVATE_ROOT_PROXY_CIDRS").split(",").map(&:strip)
        .reject(&:empty?)
      if private_root_proxy_cidrs.empty?
        raise "PRIVATE_ROOT_PROXY_CIDRS must identify the exact private Root edge network"
      end
      config.x.platform_auth.private_proxy_networks = private_root_proxy_cidrs.map do |cidr|
        IPAddr.new(cidr)
      end.freeze
      platform_root_authentication_enabled =
        ENV.fetch("PLATFORM_ROOT_AUTHENTICATION_ENABLED", "false") == "true"
      if platform_root_authentication_enabled
        device_ingress_signing_key = ENV.fetch("PLATFORM_ROOT_INGRESS_SIGNING_KEY")
        if device_ingress_signing_key.bytesize < 32
          raise "PLATFORM_ROOT_INGRESS_SIGNING_KEY must contain at least 32 bytes"
        end
        config.x.platform_auth.device_ingress_signing_key = device_ingress_signing_key.freeze
        config.x.platform_auth.managed_device_enforced = true
      else
        config.x.platform_auth.device_ingress_signing_key = nil
        config.x.platform_auth.managed_device_enforced = false
      end
    else
      private_root_proxy_cidrs = ENV.fetch("PRIVATE_ROOT_PROXY_CIDRS", "").split(",").map(&:strip)
        .reject(&:empty?)
      config.x.platform_auth.private_proxy_networks = private_root_proxy_cidrs.map do |cidr|
        IPAddr.new(cidr)
      end.freeze
      device_ingress_signing_key = ENV.fetch(
        "PLATFORM_ROOT_INGRESS_SIGNING_KEY", "development-only-root-ingress-key"
      )
      managed_device_enforced = ENV.fetch("PLATFORM_ROOT_MANAGED_DEVICE_ENFORCED", "false")
      unless %w[true false].include?(managed_device_enforced)
        raise "PLATFORM_ROOT_MANAGED_DEVICE_ENFORCED must be true or false"
      end
      if managed_device_enforced == "true" && device_ingress_signing_key.bytesize < 32
        raise "PLATFORM_ROOT_INGRESS_SIGNING_KEY must contain at least 32 bytes"
      end
      config.x.platform_auth.device_ingress_signing_key = device_ingress_signing_key.freeze
      config.x.platform_auth.managed_device_enforced = managed_device_enforced == "true"
    end

    config.x.identity.browser_origin = if Rails.env.production?
      ENV.fetch("BROWSER_ORIGIN")
    else
      ENV.fetch("BROWSER_ORIGIN", "http://localhost:5173")
    end
    config.x.platform_auth.browser_origin = if Rails.env.production?
      ENV.fetch("PLATFORM_ROOT_BROWSER_ORIGIN")
    else
      ENV.fetch("PLATFORM_ROOT_BROWSER_ORIGIN", config.x.identity.browser_origin)
    end
    config.x.identity.brand_operational_session_cookie_name = if Rails.env.production?
      "__Host-after_four_brand_operational"
    else
      "after_four_brand_operational"
    end
    config.x.identity.legacy_workforce_session_cookie_name = if Rails.env.production?
      "__Host-after_four_session"
    else
      "after_four_session"
    end
    config.x.platform_auth.legacy_owner_session_cookie_name = if Rails.env.production?
      "__Host-after_four_brand_owner"
    else
      "after_four_brand_owner"
    end
    config.x.identity.session_cookie_name =
      config.x.identity.brand_operational_session_cookie_name

    config.x.platform_auth.root_session_cookie_name = if Rails.env.production?
      "__Host-after_four_platform_root"
    else
      "after_four_platform_root"
    end
    config.x.platform_auth.owner_session_cookie_name =
      config.x.identity.brand_operational_session_cookie_name
    config.x.platform_auth.session_idle_seconds = 15.minutes.to_i
    config.x.platform_auth.session_absolute_seconds = 8.hours.to_i
    config.x.platform_auth.ceremony_seconds = 5.minutes.to_i
    config.x.platform_auth.step_up_seconds = 5.minutes.to_i
    config.x.platform_auth.recovery_delay_seconds = ENV.fetch(
      "PLATFORM_ROOT_RECOVERY_DELAY_SECONDS", 30.minutes.to_i
    ).to_i
    config.x.platform_auth.recovery_request_seconds = ENV.fetch(
      "PLATFORM_ROOT_RECOVERY_REQUEST_SECONDS", 24.hours.to_i
    ).to_i
    config.x.platform_auth.recovery_enrollment_seconds = ENV.fetch(
      "PLATFORM_ROOT_RECOVERY_ENROLLMENT_SECONDS", 30.minutes.to_i
    ).to_i
    platform_root_authentication_enabled = if Rails.env.production?
      value = ENV.fetch("PLATFORM_ROOT_AUTHENTICATION_ENABLED", "false")
      unless %w[true false].include?(value)
        raise "PLATFORM_ROOT_AUTHENTICATION_ENABLED must be true or false"
      end

      value == "true"
    else
      true
    end
    config.x.platform_auth.authentication_enabled = platform_root_authentication_enabled
    config.x.platform_auth.root_pin_pepper = if Rails.env.production? && platform_root_authentication_enabled
      ENV.fetch("PLATFORM_ROOT_PIN_PEPPER")
    elsif !Rails.env.production?
      ENV.fetch("PLATFORM_ROOT_PIN_PEPPER", "development-root-pin-pepper-not-for-production")
    end
    config.x.platform_auth.pin_reset_verifier_key = if Rails.env.production? && platform_root_authentication_enabled
      ENV.fetch("PLATFORM_ROOT_PIN_RESET_VERIFIER_KEY")
    elsif !Rails.env.production?
      ENV.fetch("PLATFORM_ROOT_PIN_RESET_VERIFIER_KEY", "development-pin-reset-verifier-key-not-for-production")
    end
    config.x.platform_auth.totp_recovery_verifier_key = if Rails.env.production? &&
        platform_root_authentication_enabled
      ENV.fetch("PLATFORM_ROOT_TOTP_RECOVERY_VERIFIER_KEY")
    elsif !Rails.env.production?
      ENV.fetch("PLATFORM_ROOT_TOTP_RECOVERY_VERIFIER_KEY", "development-totp-recovery-verifier-key-not-for-production")
    end
  end
end
