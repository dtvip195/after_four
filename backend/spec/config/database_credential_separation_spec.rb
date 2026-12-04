require "rails_helper"
require "erb"
require "yaml"

RSpec.describe "production database credential separation" do
  ENVIRONMENT_KEYS = %w[
    AFTER_FOUR_DATABASE_MODE AFTER_FOUR_DATABASE_ROLE_PREFIX AFTER_FOUR_PROCESS_ROLE
    DATABASE_URL MIGRATION_DATABASE_URL
    IDENTITY_AUTHENTICATION_DATABASE_URL MIGRATION_OBJECT_OWNER_ROLE PROVISIONING_DATABASE_URL
    PREPARATION_WORKER_DATABASE_URL RUNTIME_DATABASE_URL
  ].freeze

  around do |example|
    original = ENVIRONMENT_KEYS.to_h { |key| [ key, ENV[key] ] }
    ENVIRONMENT_KEYS.each { |key| ENV.delete(key) }
    example.run
  ensure
    original.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
  end

  it "selects the runtime URL for production runtime processes" do
    ENV["AFTER_FOUR_DATABASE_MODE"] = "runtime"
    ENV["RUNTIME_DATABASE_URL"] = "postgresql://runtime.example.invalid/app"

    expect(rendered_production_configuration.fetch("url")).to eq(ENV.fetch("RUNTIME_DATABASE_URL"))
  end

  it "selects the migration URL for an isolated migration process" do
    ENV["AFTER_FOUR_DATABASE_MODE"] = "migration"
    ENV["MIGRATION_DATABASE_URL"] = "postgresql://migration.example.invalid/app"
    ENV["MIGRATION_OBJECT_OWNER_ROLE"] = "after_four_object_owner"

    configuration = rendered_production_configuration
    expect(configuration.fetch("url")).to eq(ENV.fetch("MIGRATION_DATABASE_URL"))
    expect(configuration.fetch("variables").fetch("role")).to eq("after_four_object_owner")
  end

  it "rejects exposing migration credentials to a runtime process" do
    ENV["RUNTIME_DATABASE_URL"] = "postgresql://runtime.example.invalid/app"
    ENV["MIGRATION_DATABASE_URL"] = "postgresql://migration.example.invalid/app"

    expect { load_initializer_as_production }.to raise_error(
      RuntimeError, "MIGRATION_DATABASE_URL must not be exposed to the runtime process"
    )
  end

  it "rejects exposing provisioning credentials to an application process" do
    ENV["RUNTIME_DATABASE_URL"] = "postgresql://runtime.example.invalid/app"
    ENV["PROVISIONING_DATABASE_URL"] = "postgresql://provisioner.example.invalid/app"

    expect { load_initializer_as_production }.to raise_error(
      RuntimeError, "PROVISIONING_DATABASE_URL must not be exposed to an application process"
    )
  end

  it "rejects the legacy shared database URL" do
    ENV["RUNTIME_DATABASE_URL"] = "postgresql://runtime.example.invalid/app"
    ENV["DATABASE_URL"] = "postgresql://shared.example.invalid/app"

    expect { load_initializer_as_production }.to raise_error(
      RuntimeError, "DATABASE_URL is unsupported; use the mode-specific database URL"
    )
  end

  it "rejects an absent role-specific URL" do
    ENV["AFTER_FOUR_DATABASE_MODE"] = "migration"

    expect { load_initializer_as_production }.to raise_error(
      RuntimeError, "MIGRATION_DATABASE_URL is required"
    )
  end

  it "rejects the Identity authentication executor URL in a runtime process" do
    ENV["RUNTIME_DATABASE_URL"] = "postgresql://runtime.example.invalid/app"
    ENV["IDENTITY_AUTHENTICATION_DATABASE_URL"] =
      "postgresql://identity-authentication.example.invalid/app"

    expect { load_initializer_as_production }.to raise_error(
      RuntimeError, "IDENTITY_AUTHENTICATION_DATABASE_URL must not be exposed to the runtime process"
    )
  end

  it "accepts a runtime process with only the runtime URL" do
    ENV["RUNTIME_DATABASE_URL"] = "postgresql://runtime.example.invalid/app"
    ENV["AFTER_FOUR_PROCESS_ROLE"] = "runtime"

    expect { load_initializer_as_production }.not_to raise_error
  end

  it "selects only the Identity executor URL for an authentication process" do
    ENV["AFTER_FOUR_DATABASE_MODE"] = "authentication"
    ENV["AFTER_FOUR_PROCESS_ROLE"] = "authentication"
    ENV["IDENTITY_AUTHENTICATION_DATABASE_URL"] =
      "postgresql://identity-authentication.example.invalid/app"

    expect(rendered_production_configuration.fetch("url"))
      .to eq(ENV.fetch("IDENTITY_AUTHENTICATION_DATABASE_URL"))
    expect { load_initializer_as_production }.not_to raise_error
  end

  it "selects only the bounded Preparation worker URL for an intake worker process" do
    ENV["AFTER_FOUR_DATABASE_MODE"] = "preparation_worker"
    ENV["AFTER_FOUR_PROCESS_ROLE"] = "preparation_worker"
    ENV["PREPARATION_WORKER_DATABASE_URL"] =
      "postgresql://preparation-worker.example.invalid/app"

    expect(rendered_production_configuration.fetch("url"))
      .to eq(ENV.fetch("PREPARATION_WORKER_DATABASE_URL"))
    expect { load_initializer_as_production }.not_to raise_error
  end

  it "rejects a route process role that does not match its database authority" do
    ENV["AFTER_FOUR_DATABASE_MODE"] = "authentication"
    ENV["AFTER_FOUR_PROCESS_ROLE"] = "runtime"
    ENV["IDENTITY_AUTHENTICATION_DATABASE_URL"] =
      "postgresql://identity-authentication.example.invalid/app"

    expect { load_initializer_as_production }.to raise_error(
      RuntimeError,
      "AFTER_FOUR_PROCESS_ROLE must match AFTER_FOUR_DATABASE_MODE=authentication"
    )
  end

  it "accepts an isolated migration URL with the expected non-login owner" do
    ENV["AFTER_FOUR_DATABASE_MODE"] = "migration"
    ENV["MIGRATION_DATABASE_URL"] = "postgresql://migration.example.invalid/app"
    ENV["MIGRATION_OBJECT_OWNER_ROLE"] = "after_four_object_owner"

    expect { load_initializer_as_production }.not_to raise_error
  end

  it "rejects an unexpected migration owner role" do
    ENV["AFTER_FOUR_DATABASE_MODE"] = "migration"
    ENV["MIGRATION_DATABASE_URL"] = "postgresql://migration.example.invalid/app"
    ENV["MIGRATION_OBJECT_OWNER_ROLE"] = "postgres"

    expect { load_initializer_as_production }.to raise_error(
      RuntimeError, "MIGRATION_OBJECT_OWNER_ROLE must identify after_four_object_owner"
    )
  end

  def rendered_production_configuration
    source = ERB.new(Rails.root.join("config/database.yml").read).result
    YAML.safe_load(source, aliases: true).fetch("production")
  end

  def load_initializer_as_production
    allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))
    load Rails.root.join("config/initializers/database_credential_separation.rb")
  end
end
