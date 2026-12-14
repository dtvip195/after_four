require "rails_helper"

RSpec.describe Platform::NotificationEmailConfiguration do
  EMAIL_ENVIRONMENT = %w[
    PLATFORM_EMAIL_DELIVERY_ENABLED PLATFORM_EMAIL_PROCESS_ROLE RESEND_API_KEY
    RESEND_WEBHOOK_SIGNING_SECRET
  ].freeze

  around do |example|
    original = ENV.to_h.slice(*EMAIL_ENVIRONMENT)
    EMAIL_ENVIRONMENT.each { |name| ENV.delete(name) }
    example.run
  ensure
    EMAIL_ENVIRONMENT.each { |name| ENV.delete(name) }
    original.each { |name, value| ENV[name] = value }
  end

  it "allows the web process to validate with only its webhook credential" do
    ENV.update(
      "PLATFORM_EMAIL_DELIVERY_ENABLED" => "true",
      "PLATFORM_EMAIL_PROCESS_ROLE" => "webhook",
      "RESEND_WEBHOOK_SIGNING_SECRET" => "webhook-secret"
    )

    expect(described_class.new.validate!).to be(true)
  end

  it "allows the delivery worker to validate with only its provider API credential" do
    ENV.update(
      "PLATFORM_EMAIL_DELIVERY_ENABLED" => "true",
      "PLATFORM_EMAIL_PROCESS_ROLE" => "delivery",
      "RESEND_API_KEY" => "provider-api-key"
    )

    expect(described_class.new.validate!).to be(true)
  end

  it "fails closed when a process is missing its own provider credential" do
    ENV.update(
      "PLATFORM_EMAIL_DELIVERY_ENABLED" => "true",
      "PLATFORM_EMAIL_PROCESS_ROLE" => "delivery",
      "RESEND_WEBHOOK_SIGNING_SECRET" => "wrong-capability-secret"
    )

    expect { described_class.new.validate! }.to raise_error(ArgumentError, /RESEND_API_KEY/)
  end

  it "rejects an unknown email process role even while delivery is disabled" do
    ENV["PLATFORM_EMAIL_PROCESS_ROLE"] = "unbounded"

    expect { described_class.new.validate! }
      .to raise_error(ArgumentError, /unsupported PLATFORM_EMAIL_PROCESS_ROLE/)
  end
end
