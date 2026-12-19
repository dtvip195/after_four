require "rails_helper"

RSpec.describe PlatformRootIngressConfiguration do
  it "uses the development-only default only when enforcement is disabled" do
    configuration = described_class.resolve(environment: "development", enforced: "false")

    expect(configuration).to include(
      signing_key: described_class::DEFAULT_DEVELOPMENT_SIGNING_KEY,
      managed_device_enforced: false
    )
  end

  it "never supplies the development key to an unenforced operational environment" do
    %w[staging production].each do |environment|
      configuration = described_class.resolve(environment:, enforced: "false")

      expect(configuration).to include(signing_key: nil, managed_device_enforced: false)
      expect(configuration.fetch(:signing_key)).not_to eq(described_class::DEFAULT_DEVELOPMENT_SIGNING_KEY)
    end
  end

  it "preserves an explicitly supplied key when enforcement is disabled" do
    key = "operational-test-key"

    expect(described_class.resolve(environment: "staging", enforced: "false", signing_key: key))
      .to include(signing_key: key, managed_device_enforced: false)
  end

  it "requires an explicit key when managed-device enforcement is enabled" do
    expect {
      described_class.resolve(environment: "development", enforced: "true")
    }.to raise_error(KeyError, "PLATFORM_ROOT_INGRESS_SIGNING_KEY")

    %w[staging production].each do |environment|
      expect {
        described_class.resolve(environment:, enforced: "true")
      }.to raise_error(KeyError, "PLATFORM_ROOT_INGRESS_SIGNING_KEY")
    end
  end

  it "accepts an explicit operational key only when it is sufficiently long" do
    key = "k" * 32

    expect(described_class.resolve(environment: "staging", enforced: "true", signing_key: key)).to(
      include(signing_key: key, managed_device_enforced: true)
    )

    expect(described_class.resolve(environment: "production", enforced: "true", signing_key: key)).to(
      include(signing_key: key, managed_device_enforced: true)
    )
  end

  it "rejects malformed enforcement values" do
    expect {
      described_class.resolve(environment: "development", enforced: "maybe")
    }.to raise_error(ArgumentError, /must be true or false/)
  end
end
