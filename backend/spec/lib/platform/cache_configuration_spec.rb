require "spec_helper"
require_relative "../../../lib/platform/cache_configuration"

RSpec.describe Platform::CacheConfiguration do
  describe ".store" do
    it "uses memory caching in development when no Redis cache is configured" do
      expect(described_class.store(environment: {}, environment_name: "development"))
        .to eq(:memory_store)
    end

    it "fails safely to a null store in production when Redis cache is absent" do
      expect(described_class.store(environment: {}, environment_name: "production"))
        .to eq(:null_store)
    end

    it "keeps tests isolated from external Redis even when a URL is present" do
      environment = { "REDIS_CACHE_URL" => "rediss://cache.example.test:6380/0" }

      expect(described_class.store(environment:, environment_name: "test"))
        .to eq(:null_store)
    end

    it "builds a bounded, namespaced Redis cache store for an explicit URL" do
      environment = { "REDIS_CACHE_URL" => "rediss://cache.example.test:6380/0" }

      store, options = described_class.store(environment:, environment_name: "production")

      expect(store).to eq(:redis_cache_store)
      expect(options).to include(
        url: "rediss://cache.example.test:6380/0",
        namespace: "after_four:production:cache",
        connect_timeout: 1,
        read_timeout: 1,
        write_timeout: 1,
        reconnect_attempts: 1
      )
      expect(options.fetch(:error_handler)).to respond_to(:call)
    end

    it "reports cache failures without retaining exception messages that may contain credentials" do
      reporter = Class.new do
        attr_reader :reported

        def report(error, **context)
          @reported = { error:, context: }
        end
      end.new
      rails = Module.new
      rails.define_singleton_method(:error) { reporter }
      stub_const("Rails", rails)
      environment = { "REDIS_CACHE_URL" => "rediss://cache.example.test:6380/0" }
      _store, options = described_class.store(environment:, environment_name: "production")

      options.fetch(:error_handler).call(
        method: :read_entry,
        returning: nil,
        exception: RuntimeError.new("credential=must-not-escape")
      )

      expect(reporter.reported.fetch(:error).message).not_to include("must-not-escape")
      expect(reporter.reported.dig(:context, :context)).to include(
        component: "redis_cache",
        operation: :read_entry,
        exception_class: "RuntimeError"
      )
    end

    it "rejects malformed or unsupported cache URLs", :aggregate_failures do
      [
        "",
        "http://cache.example.test",
        "redis://",
        "redis://cache.example.test:notaport/0",
        "redis://cache.example.test:70000/0",
        "redis://cache.example.test/#fragment"
      ].each do |url|
        expect do
          described_class.store(
            environment: { "REDIS_CACHE_URL" => url }, environment_name: "production"
          )
        end.to raise_error(described_class::InvalidConfiguration)
      end
    end
  end
end
