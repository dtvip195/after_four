require "base64"
require "json"
require "uri"

module Platform
  class NotificationEmailConfiguration
    ROOT_EMAIL = "dat.tlt.1208@gmail.com"
    PROCESS_ROLES = %w[combined webhook delivery].freeze

    def enabled?
      ENV.fetch("PLATFORM_EMAIL_DELIVERY_ENABLED", "false") == "true"
    end

    def provider
      ENV.fetch("PLATFORM_EMAIL_PROVIDER", "resend")
    end

    def process_role
      ENV.fetch("PLATFORM_EMAIL_PROCESS_ROLE", "combined")
    end

    def from_address
      value = if Rails.env.production?
        ENV.fetch("PLATFORM_EMAIL_FROM")
      else
        ENV.fetch("PLATFORM_EMAIL_FROM", "AFTER FOUR <notifications@example.test>")
      end
      raise ArgumentError, "PLATFORM_EMAIL_FROM is invalid" if value.empty? || value.length > 320

      value
    end

    def application_url
      value = Rails.configuration.x.identity.browser_origin
      uri = URI.parse(value)
      raise ArgumentError, "BROWSER_ORIGIN must be absolute HTTP(S)" unless uri.is_a?(URI::HTTP) && uri.host

      value.delete_suffix("/")
    rescue URI::InvalidURIError
      raise ArgumentError, "BROWSER_ORIGIN must be absolute HTTP(S)"
    end

    def current_key_id
      ENV.fetch("PLATFORM_NOTIFICATION_CURRENT_KEY_ID", "local-v1")
    end

    def encryption_keys
      encoded = ENV["PLATFORM_NOTIFICATION_ENCRYPTION_KEYS"]
      return local_keys if encoded.to_s.empty? && !Rails.env.production?
      raise ArgumentError, "PLATFORM_NOTIFICATION_ENCRYPTION_KEYS is required" if encoded.to_s.empty?

      parsed = JSON.parse(encoded)
      unless parsed.is_a?(Hash) && parsed.keys.all? { |key| key.match?(/\A[a-zA-Z0-9_-]{1,40}\z/) }
        raise ArgumentError, "notification encryption key ring is invalid"
      end
      parsed.to_h do |key_id, value|
        decoded = Base64.strict_decode64(String(value))
        raise ArgumentError, "notification encryption keys must be 32 bytes" unless decoded.bytesize == 32

        [ key_id, decoded.freeze ]
      end.freeze
    rescue JSON::ParserError, ArgumentError => error
      raise ArgumentError, "notification encryption key ring is invalid: #{error.message}"
    end

    def digest_key
      encoded = ENV["PLATFORM_NOTIFICATION_DIGEST_KEY"]
      return local_digest_key if encoded.to_s.empty? && !Rails.env.production?
      raise ArgumentError, "PLATFORM_NOTIFICATION_DIGEST_KEY is required" if encoded.to_s.empty?

      decoded = Base64.strict_decode64(encoded)
      raise ArgumentError, "notification digest key must be 32 bytes" unless decoded.bytesize == 32

      decoded.freeze
    rescue ArgumentError => error
      raise ArgumentError, "notification digest key is invalid: #{error.message}"
    end

    def validate!
      raise ArgumentError, "unsupported PLATFORM_EMAIL_PROVIDER" unless provider == "resend"
      unless PROCESS_ROLES.include?(process_role)
        raise ArgumentError, "unsupported PLATFORM_EMAIL_PROCESS_ROLE"
      end
      validate_provider_credentials! if enabled?
      raise ArgumentError, "current notification key is not in the key ring" unless encryption_keys.key?(current_key_id)

      from_address
      application_url
      digest_key
      true
    end

    private

    def validate_provider_credentials!
      if %w[combined delivery].include?(process_role) && ENV["RESEND_API_KEY"].to_s.empty?
        raise ArgumentError, "RESEND_API_KEY is required"
      end
      if %w[combined webhook].include?(process_role) && ENV["RESEND_WEBHOOK_SIGNING_SECRET"].to_s.empty?
        raise ArgumentError, "RESEND_WEBHOOK_SIGNING_SECRET is required"
      end
    end

    def local_keys
      { current_key_id => derive_local_key("platform-notifications-encryption") }.freeze
    end

    def local_digest_key
      derive_local_key("platform-notifications-address-digest")
    end

    def derive_local_key(salt)
      Rails.application.key_generator.generate_key(salt, 32).freeze
    end
  end
end
