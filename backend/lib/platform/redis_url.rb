require "uri"

module Platform
  module RedisUrl
    SCHEMES = %w[redis rediss].freeze
    DEFAULT_PORT = 6379

    module_function

    def parse(value, variable_name:, error_class: ArgumentError)
      uri = URI.parse(value.to_s)
      port = uri.port || DEFAULT_PORT
      valid = SCHEMES.include?(uri.scheme) && uri.host && !uri.host.empty? &&
        uri.fragment.nil? && port.between?(1, 65_535)
      raise error_class, "#{variable_name} must be a valid redis:// or rediss:// URL" unless valid

      uri
    rescue URI::Error
      raise error_class, "#{variable_name} must be a valid redis:// or rediss:// URL"
    end

    def service_identity(uri)
      [ uri.host.downcase, uri.port || DEFAULT_PORT ]
    end
  end
end
