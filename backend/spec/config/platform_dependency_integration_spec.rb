require "rails_helper"
require "yaml"

RSpec.describe "Core platform dependency integration" do
  it "keeps the test suite isolated from external cache and queue services" do
    expect(Rails.cache).to be_a(ActiveSupport::Cache::NullStore)
    expect(ActiveJob::Base.queue_adapter).to be_a(ActiveJob::QueueAdapters::TestAdapter)
  end

  it "loads the Sidekiq-owned Active Job adapter without connecting to Redis" do
    expect(ActiveJob::QueueAdapters.lookup(:sidekiq).name)
      .to eq("ActiveJob::QueueAdapters::SidekiqAdapter")
  end

  it "declares only the staged default and low-priority probe queues" do
    configuration = YAML.safe_load_file(Rails.root.join("config/sidekiq.yml"), permitted_classes: [ Symbol ])

    expect(configuration.fetch(:concurrency)).to eq(5)
    expect(configuration.fetch(:queues)).to eq([ [ "default", 3 ], [ "platform_low", 1 ] ])
  end

  it "degrades Redis cache reads to misses when its service is unavailable" do
    failure = Redis::CannotConnectError.new("cache unavailable")
    failing_redis = Object.new
    failing_redis.define_singleton_method(:get) { |_key| raise failure }
    reports = []
    error_handler = lambda do |method:, returning:, exception:|
      reports << { method:, returning:, exception: }
    end
    store = ActiveSupport::Cache::RedisCacheStore.new(
      redis: failing_redis,
      pool: false,
      namespace: "after_four:test:cache",
      error_handler:
    )

    expect(store.read("non_authoritative-key")).to be_nil
    expect(reports).to contain_exactly(
      method: :read_entry,
      returning: nil,
      exception: failure
    )
  end
end
