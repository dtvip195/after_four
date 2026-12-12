require "rails_helper"

RSpec.describe Identity::Infrastructure::PlatformRootFactorPolicySelection do
  subject(:selection) { described_class }

  it "selects the Development policy only for an explicit opt-in on the exact Development database" do
    policy = selection.resolve(
      flag_value: "true",
      environment: "development",
      database_name: "after_four_development"
    )

    expect(policy.version).to eq("root-webauthn-dev-single-factor-v1")
  end

  it "keeps the canonical policy when the opt-in is disabled" do
    %w[development test staging production].each do |environment|
      policy = selection.resolve(
        flag_value: "false",
        environment:,
        database_name: environment == "development" ? "another_development" : "after_four_#{environment}"
      )

      expect(policy.version).to eq("root-webauthn-v1")
    end
  end

  it "fails closed when the opt-in is enabled outside the exact Development boundary" do
    invalid_boundaries = [
      [ "production", "after_four_production" ],
      [ "staging", "after_four_staging" ],
      [ "test", "after_four_test" ],
      [ "development", "another_development" ]
    ]

    invalid_boundaries.each do |environment, database_name|
      expect do
        selection.resolve(flag_value: "true", environment:, database_name:)
      end.to raise_error(Identity::Infrastructure::PlatformRootFactorPolicySelection::ConfigurationError)
    end
  end

  it "rejects ambiguous flag values" do
    expect do
      selection.resolve(
        flag_value: "1",
        environment: "development",
        database_name: "after_four_development"
      )
    end.to raise_error(Identity::Infrastructure::PlatformRootFactorPolicySelection::ConfigurationError)
  end

  it "fails closed when the Development policy schema migration is missing" do
    policy = selection.resolve(
      flag_value: "true",
      environment: "development",
      database_name: "after_four_development"
    )

    expect do
      selection.ensure_schema_ready!(policy:, migration_versions: [ 20_261_207_001_000 ])
    end.to raise_error(
      described_class::ConfigurationError,
      "Development Platform Root policy requires migration 20261207002000"
    )
    expect do
      selection.ensure_schema_ready!(policy:, migration_versions: [ 20_261_207_002_000 ])
    end.not_to raise_error
  end
end
