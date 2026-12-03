require "spec_helper"
require_relative "../../../lib/platform/background_job_configuration"

RSpec.describe Platform::BackgroundJobConfiguration do
  describe ".load" do
    it "keeps Solid Queue as the default adapter" do
      configuration = described_class.load(environment: {})

      expect(configuration.adapter).to eq(:solid_queue)
      expect(configuration.redis_url).to be_nil
      expect(configuration).to be_frozen
    end

    it "stages Sidekiq only with its dedicated Redis URL" do
      environment = {
        "ACTIVE_JOB_QUEUE_ADAPTER" => "sidekiq",
        "REDIS_SIDEKIQ_URL" => "rediss://jobs.example.test:6380/0",
        "REDIS_CACHE_URL" => "rediss://cache.example.test:6380/0"
      }

      configuration = described_class.load(environment:)

      expect(configuration.adapter).to eq(:sidekiq)
      expect(configuration.redis_url).to eq("rediss://jobs.example.test:6380/0")
    end

    it "rejects Sidekiq without a dedicated Redis service" do
      expect do
        described_class.load(environment: { "ACTIVE_JOB_QUEUE_ADAPTER" => "sidekiq" })
      end.to raise_error(described_class::InvalidConfiguration, /REDIS_SIDEKIQ_URL/)
    end

    it "rejects cache and job queues sharing one Redis URL" do
      shared_url = "rediss://shared.example.test:6380/0"
      environment = {
        "ACTIVE_JOB_QUEUE_ADAPTER" => "sidekiq",
        "REDIS_SIDEKIQ_URL" => shared_url,
        "REDIS_CACHE_URL" => shared_url
      }

      expect { described_class.load(environment:) }
        .to raise_error(described_class::InvalidConfiguration, /distinct Redis services/)
    end

    it "does not mistake logical Redis databases for service isolation" do
      environment = {
        "ACTIVE_JOB_QUEUE_ADAPTER" => "sidekiq",
        "REDIS_SIDEKIQ_URL" => "rediss://shared.example.test:6380/1",
        "REDIS_CACHE_URL" => "rediss://shared.example.test:6380/0"
      }

      expect { described_class.load(environment:) }
        .to raise_error(described_class::InvalidConfiguration, /distinct Redis services/)
    end

    it "rejects unsupported adapters and malformed Sidekiq URLs", :aggregate_failures do
      expect do
        described_class.load(environment: { "ACTIVE_JOB_QUEUE_ADAPTER" => "inline" })
      end.to raise_error(described_class::InvalidConfiguration, /ACTIVE_JOB_QUEUE_ADAPTER/)
      expect do
        described_class.load(
          environment: {
            "ACTIVE_JOB_QUEUE_ADAPTER" => "sidekiq",
            "REDIS_SIDEKIQ_URL" => "http://jobs.example.test"
          }
        )
      end.to raise_error(described_class::InvalidConfiguration, /REDIS_SIDEKIQ_URL/)
    end
  end
end
