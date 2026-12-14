require "rails_helper"

RSpec.describe Platform::SecurityRateLimitStore do
  it "fails closed and reports a bounded error when the security Redis store is unavailable" do
    unavailable_store = Class.new do
      def increment(*)
        raise Redis::CannotConnectError, "security Redis unavailable"
      end
    end.new
    allow(Rails.error).to receive(:report)

    result = described_class.new(unavailable_store).increment("root-authentication", 1, expires_in: 1.minute)

    expect(result).to eq(Float::INFINITY)
    expect(Rails.error).to have_received(:report).with(
      an_instance_of(RuntimeError),
      severity: :error,
      context: {
        component: "security_rate_limit",
        exception_class: "Redis::CannotConnectError"
      }
    )
  end

  it "requires an explicit dedicated Redis URL in production" do
    expect do
      described_class.build(environment: {}, environment_name: "production")
    end.to raise_error(KeyError, /REDIS_SECURITY_URL/)
  end

  it "keeps non-production authentication tests independent of Redis" do
    store = described_class.build(environment: {}, environment_name: "test")

    expect(store.read("root-authentication")).to eq(0)
    expect(store.increment("root-authentication", 1, expires_in: 1.minute)).to eq(1)
    expect(store.read("root-authentication")).to eq(1)
    store.clear_for_test!
    expect(store.increment("root-authentication", 1, expires_in: 1.minute)).to eq(1)
  end

  it "does not expose rate-limit clearing outside test" do
    store = described_class.build(environment: {}, environment_name: "development")

    expect { store.clear_for_test! }
      .to raise_error(described_class::InvalidConfiguration, /only be cleared in test/)
  end
end
