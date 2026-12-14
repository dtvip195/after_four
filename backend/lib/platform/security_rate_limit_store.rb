require_relative "redis_url"

module Platform
  class SecurityRateLimitStore
    URL_VARIABLE = "REDIS_SECURITY_URL"
    InvalidConfiguration = Class.new(ArgumentError)

    def self.build(environment: ENV, environment_name: Rails.env.to_s)
      store = if environment_name == "production"
        raw_url = environment.fetch(URL_VARIABLE)
        RedisUrl.parse(raw_url, variable_name: URL_VARIABLE, error_class: InvalidConfiguration)
        ActiveSupport::Cache::RedisCacheStore.new(
          url: raw_url,
          namespace: "after_four:#{environment_name}:security-limit",
          connect_timeout: 1,
          read_timeout: 1,
          write_timeout: 1,
          reconnect_attempts: 0
        )
      else
        ActiveSupport::Cache::MemoryStore.new(namespace: "after_four:#{environment_name}:security-limit")
      end

      new(store, environment_name:)
    end

    def initialize(store, environment_name: Rails.env.to_s)
      @store = store
      @environment_name = environment_name
    end

    def increment(key, amount = 1, **options)
      store.increment(key, amount, **options) || Float::INFINITY
    rescue StandardError => error
      report_unavailable(error)
      Float::INFINITY
    end

    def read(key)
      value = store.read(key)
      value.nil? ? 0 : Integer(value)
    rescue StandardError => error
      report_unavailable(error)
      Float::INFINITY
    end

    def clear_for_test!
      unless environment_name == "test"
        raise InvalidConfiguration, "security rate-limit state can only be cleared in test"
      end

      store.clear
    end

    private

    attr_reader :store, :environment_name

    def report_unavailable(error)
      Rails.error.report(
        RuntimeError.new("Security rate-limit store unavailable"),
        severity: :error,
        context: { component: "security_rate_limit", exception_class: error.class.name }
      )
    end
  end
end
