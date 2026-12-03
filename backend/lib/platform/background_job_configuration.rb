require_relative "redis_url"

module Platform
  class BackgroundJobConfiguration
    ADAPTER_VARIABLE = "ACTIVE_JOB_QUEUE_ADAPTER"
    SIDEKIQ_URL_VARIABLE = "REDIS_SIDEKIQ_URL"
    CACHE_URL_VARIABLE = "REDIS_CACHE_URL"
    ALLOWED_ADAPTERS = %w[solid_queue sidekiq].freeze

    InvalidConfiguration = Class.new(ArgumentError)

    class Configuration
      attr_reader :adapter, :redis_url

      def initialize(adapter:, redis_url:)
        @adapter = adapter
        @redis_url = redis_url
        freeze
      end
    end

    def self.load(environment: ENV)
      adapter_name = environment.fetch(ADAPTER_VARIABLE, "solid_queue")
      unless ALLOWED_ADAPTERS.include?(adapter_name)
        raise InvalidConfiguration, "#{ADAPTER_VARIABLE} must be solid_queue or sidekiq"
      end

      return Configuration.new(adapter: :solid_queue, redis_url: nil) if adapter_name == "solid_queue"

      sidekiq_url = environment[SIDEKIQ_URL_VARIABLE]
      sidekiq_uri = RedisUrl.parse(
        sidekiq_url, variable_name: SIDEKIQ_URL_VARIABLE, error_class: InvalidConfiguration
      )
      enforce_distinct_cache_service!(environment[CACHE_URL_VARIABLE], sidekiq_uri)

      Configuration.new(adapter: :sidekiq, redis_url: sidekiq_url)
    end

    def self.enforce_distinct_cache_service!(cache_url, sidekiq_uri)
      return if cache_url.nil?

      cache_uri = RedisUrl.parse(
        cache_url, variable_name: CACHE_URL_VARIABLE, error_class: InvalidConfiguration
      )
      return unless RedisUrl.service_identity(cache_uri) == RedisUrl.service_identity(sidekiq_uri)

      raise InvalidConfiguration, "cache and jobs require distinct Redis services"
    end
    private_class_method :enforce_distinct_cache_service!
  end
end
