require "uri"

configured_origins = ENV.fetch(
  "PLATFORM_WEBAUTHN_ORIGINS",
  Rails.configuration.x.identity.browser_origin
).split(",").map(&:strip).reject(&:empty?).uniq.freeze
raise "PLATFORM_WEBAUTHN_ORIGINS must contain at least one exact origin" if configured_origins.empty?

configured_origins.each do |origin|
  parsed = URI.parse(origin)
  unless parsed.is_a?(URI::HTTP) && parsed.host && parsed.path.to_s.empty?
    raise "PLATFORM_WEBAUTHN_ORIGINS entries must be exact HTTP(S) origins"
  end
  if Rails.env.production? && parsed.scheme != "https"
    raise "PLATFORM_WEBAUTHN_ORIGINS must use HTTPS in production"
  end
end

WebAuthn.configure do |config|
  config.allowed_origins = configured_origins
  config.allowed_top_origins = []
  config.verify_cross_origin = true
  config.rp_id = ENV.fetch("PLATFORM_WEBAUTHN_RP_ID", URI.parse(configured_origins.first).host)
  config.rp_name = "AFTER FOUR Platform Administration"
  config.credential_options_timeout = 300_000
  config.encoding = :base64url
end
