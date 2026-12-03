require_relative "redis_url"

module Platform
  class CacheConfiguration
    URL_VARIABLE = "REDIS_CACHE_URL"
    InvalidConfiguration = Class.new(ArgumentError)
    CacheOperationFailure = Class.new(StandardError)

    def self.store(environment: ENV, environment_name: Rails.env.to_s)
      return :null_store if environment_name == "test"

      raw_url = environment[URL_VARIABLE]
      return environment_name == "development" ? :memory_store : :null_store if raw_url.nil?

      RedisUrl.parse(raw_url, variable_name: URL_VARIABLE, error_class: InvalidConfiguration)

      [
        :redis_cache_store,
        {
          url: raw_url,
          namespace: "after_four:#{environment_name}:cache",
          connect_timeout: 1,
          read_timeout: 1,
          write_timeout: 1,
          reconnect_attempts: 1,
          error_handler: error_handler
        }
      ]
    end

    def self.error_handler
      lambda do |method:, returning:, exception:|
        next unless defined?(Rails) && Rails.respond_to?(:error)

        sanitized_error = CacheOperationFailure.new("Redis cache operation failed")
        sanitized_error.set_backtrace(exception.backtrace)
        Rails.error.report(
          sanitized_error,
          severity: :warning,
          context: {
            component: "redis_cache",
            operation: method,
            fallback: returning.class.name,
            exception_class: exception.class.name
          }
        )
      end
    end
    private_class_method :error_handler
  end
end
