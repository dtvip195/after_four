require "active_support/core_ext/integer/time"
require "uri"

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"

  # Assume all access to the app is happening through a SSL-terminating reverse proxy.
  config.assume_ssl = true

  # Force all access to the app over SSL, use Strict-Transport-Security, and use secure cookies.
  config.force_ssl = true

  required_browser_hosts = [
    Rails.configuration.x.identity.browser_origin,
    Rails.configuration.x.platform_auth.browser_origin
  ].map { |origin| URI.parse(origin).host }.uniq
  allowed_hosts = ENV.fetch("APPLICATION_HOSTS", required_browser_hosts.join(","))
    .split(",").map(&:strip).reject(&:empty?)
  raise "APPLICATION_HOSTS must contain at least one hostname" if allowed_hosts.empty?
  unless (required_browser_hosts - allowed_hosts).empty?
    raise "APPLICATION_HOSTS must include the public browser and private Platform Root hosts"
  end
  config.hosts = allowed_hosts

  config.action_dispatch.default_headers.merge!(
    "Referrer-Policy" => "no-referrer",
    "Permissions-Policy" =>
      "camera=(), microphone=(), geolocation=(), payment=(), " \
      "publickey-credentials-create=(self), publickey-credentials-get=(self)",
    "X-Content-Type-Options" => "nosniff",
    "X-Frame-Options" => "DENY"
  )

  # Skip http-to-https redirect for the default health check endpoint.
  # config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Log structured events to STDOUT with the current request id as a tag.
  logger = ActiveSupport::Logger.new(STDOUT)
  logger.formatter = Platform::StructuredLogFormatter.new
  config.logger = ActiveSupport::TaggedLogging.new(logger)

  # Change to "debug" to log everything (including potentially personally-identifiable information!).
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/health/live"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Cache is an optional performance service and never an authority source.
  # Missing Redis configuration disables caching instead of using process-local state.
  config.cache_store = Platform::CacheConfiguration.store(environment_name: "production")

  # Production images are immutable and do not carry schema-dump tooling. The
  # designated migration step applies reviewed migrations; CI owns checking
  # that db/structure.sql remains current.
  config.active_record.dump_schema_after_migration = false

  # Only use :id for inspections in production.
  config.active_record.attributes_for_inspect = [ :id ]

  # Host authorization remains active for health endpoints as well as API requests.
end
