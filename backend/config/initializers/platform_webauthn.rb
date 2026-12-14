require "uri"

parse_origins = lambda do |environment_name, default_origin|
  origins = ENV.fetch(environment_name, default_origin)
    .split(",").map(&:strip).reject(&:empty?).uniq.freeze
  raise "#{environment_name} must contain at least one exact origin" if origins.empty?

  origins.each do |origin|
    parsed = URI.parse(origin)
    unless parsed.is_a?(URI::HTTP) && parsed.host && parsed.userinfo.nil? &&
        parsed.path.to_s.empty? && parsed.query.nil? && parsed.fragment.nil?
      raise "#{environment_name} entries must be exact HTTP(S) origins"
    end
    if Rails.env.production? && parsed.scheme != "https"
      raise "#{environment_name} must use HTTPS in production"
    end
  end
  origins
end

parse_rp_id = lambda do |environment_name, origins|
  rp_id = if Rails.env.production?
    ENV.fetch(environment_name)
  else
    ENV.fetch(environment_name, URI.parse(origins.first).host)
  end
  unless rp_id.match?(/\A[a-z0-9.-]+\z/i) && !rp_id.start_with?(".")
    raise "#{environment_name} must be a hostname, not a URL"
  end
  unless origins.all? do |origin|
    origin_host = URI.parse(origin).host
    origin_host == rp_id || origin_host.end_with?(".#{rp_id}")
  end
    raise "#{environment_name} must be registrable for every configured origin"
  end
  rp_id
end

business_origins = parse_origins.call(
  "BUSINESS_WEBAUTHN_ORIGINS",
  Rails.configuration.x.identity.browser_origin
)
business_rp_id = parse_rp_id.call("BUSINESS_WEBAUTHN_RP_ID", business_origins)

WebAuthn.configure do |config|
  config.allowed_origins = business_origins
  config.allowed_top_origins = []
  config.verify_cross_origin = true
  config.rp_id = business_rp_id
  config.rp_name = "AFTER FOUR"
  config.credential_options_timeout = 300_000
  config.encoding = :base64url
end

platform_origins = parse_origins.call(
  "PLATFORM_WEBAUTHN_ORIGINS",
  Rails.configuration.x.platform_auth.browser_origin
)
platform_rp_id = parse_rp_id.call("PLATFORM_WEBAUTHN_RP_ID", platform_origins)
if Rails.env.production?
  origin_within_rp = lambda do |origin, rp_id|
    host = URI.parse(origin).host
    host == rp_id || host.end_with?(".#{rp_id}")
  end
  cross_plane_scope = business_rp_id == platform_rp_id ||
    platform_origins.any? { |origin| origin_within_rp.call(origin, business_rp_id) } ||
    business_origins.any? { |origin| origin_within_rp.call(origin, platform_rp_id) }
  if cross_plane_scope
    raise "business and Platform Root WebAuthn RP IDs must have independent hostname scope"
  end
end
Rails.configuration.x.platform_auth.webauthn_relying_party = WebAuthn::RelyingParty.new(
  allowed_origins: platform_origins,
  allowed_top_origins: [],
  verify_cross_origin: true,
  id: platform_rp_id,
  name: "AFTER FOUR Platform Administration",
  credential_options_timeout: 300_000,
  encoding: :base64url
)
