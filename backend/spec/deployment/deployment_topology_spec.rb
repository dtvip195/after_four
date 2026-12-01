require "spec_helper"
require "pathname"
require "yaml"

RSpec.describe "deployment security topology" do
  let(:backend_root) { Pathname.new(__dir__).join("../..").expand_path }
  let(:development_compose) do
    YAML.safe_load(File.read(backend_root.join("compose.yml")), aliases: true)
  end
  let(:proof_compose) do
    YAML.safe_load(File.read(backend_root.join("compose.production-proof.yml")), aliases: true)
  end

  it "keeps development host bindings on loopback and mounts Gate tooling read-only" do
    backend = development_compose.fetch("services").fetch("backend")
    database = development_compose.fetch("services").fetch("database")

    expect(backend.fetch("ports")).to eq([ "127.0.0.1:${BACKEND_PORT:-3000}:3000" ])
    expect(database.fetch("ports")).to eq([ "127.0.0.1:${POSTGRES_PORT:-55432}:5432" ])
    expect(backend.fetch("volumes")).to include("../tools:/tools:ro")
  end

  it "uses an unpublished database and internal proof networks" do
    services = proof_compose.fetch("services")
    database = services.fetch("database")
    backend = services.fetch("backend")

    expect(database).not_to have_key("ports")
    expect(database.fetch("networks")).to eq([ "data" ])
    expect(services.fetch("worker").fetch("networks")).to eq([ "data" ])
    expect(services.fetch("migration").fetch("networks")).to eq([ "data" ])
    expect(backend.fetch("networks")).to contain_exactly("edge", "data")
    expect(backend.fetch("ports")).to eq([ "127.0.0.1:${AF_PROOF_PORT:-3000}:3000" ])
    expect(proof_compose.dig("networks", "data", "internal")).to be(true)
    expect(proof_compose.dig("networks", "edge", "internal")).to be(false)
  end

  it "separates provisioning, migration, and runtime credential inputs" do
    services = proof_compose.fetch("services")
    migration = services.fetch("migration")
    backend = services.fetch("backend")
    worker = services.fetch("worker")
    provisioning = services.fetch("provisioning")

    expect(migration.dig("environment", "MIGRATION_DATABASE_URL_FILE"))
      .to eq("/run/secrets/database_url_migration")
    expect(backend.dig("environment", "RUNTIME_DATABASE_URL_FILE"))
      .to eq("/run/secrets/database_url_runtime")
    expect(worker.dig("environment", "RUNTIME_DATABASE_URL_FILE"))
      .to eq("/run/secrets/database_url_runtime")
    expect(provisioning.dig("environment", "PROVISIONING_DATABASE_URL_FILE"))
      .to eq("/run/secrets/database_url_provisioning")
    expect(migration.dig("environment", "AFTER_FOUR_DATABASE_MODE")).to eq("migration")
    expect(migration.dig("environment", "AFTER_FOUR_MIGRATION_EXPECTED_DATABASE"))
      .to eq("${AF_PROOF_DATABASE:-after_four_proof}")
    expect(backend.dig("environment", "AFTER_FOUR_DATABASE_MODE")).to eq("runtime")
    expect(provisioning.dig("environment", "AFTER_FOUR_DATABASE_MODE")).to eq("provisioning")
    expect(provisioning.dig("environment", "SECRET_KEY_BASE_FILE")).to eq("")
    expect(migration.fetch("secrets")).to include("database_url_migration")
    expect(backend.fetch("secrets")).to include("database_url_runtime")
    expect(worker.fetch("secrets")).to include("database_url_runtime")
    expect(provisioning.fetch("secrets")).to eq([ "database_url_provisioning" ])
    expect(proof_compose.fetch("secrets").keys).to include(
      "database_url_migration",
      "database_url_provisioning",
      "database_url_runtime",
      "database_bootstrap_password",
      "secret_key_base"
    )
  end

  it "drops application privileges and makes application roots read-only" do
    services = proof_compose.fetch("services")

    %w[backend worker migration provisioning].each do |name|
      service = services.fetch(name)
      expect(service.fetch("user")).to eq("10001:10001"), name
      expect(service.fetch("read_only")).to be(true), name
      expect(service.fetch("cap_drop")).to eq([ "ALL" ]), name
      expect(service.fetch("security_opt")).to include("no-new-privileges:true"), name
      expect(service.fetch("tmpfs")).to include(a_string_starting_with("/app/tmp:")), name
      expect(service.fetch("tmpfs")).to include(a_string_starting_with("/app/log:")), name
    end

    database = services.fetch("database")
    expect(database.fetch("read_only")).to be(true)
    expect(database.fetch("cap_drop")).to eq([ "ALL" ])
    expect(database.fetch("security_opt")).to include("no-new-privileges:true")
    expect(database.fetch("cap_add")).to contain_exactly(
      "CHOWN", "DAC_OVERRIDE", "FOWNER", "SETGID", "SETUID"
    )
  end

  it "builds a multi-stage non-root runtime without test source" do
    dockerfile = File.read(backend_root.join("Dockerfile.production"))

    expect(dockerfile.scan(/^FROM /).length).to eq(2)
    expect(dockerfile).to include("FROM ${RUBY_IMAGE} AS build", "FROM ${RUBY_IMAGE} AS runtime")
    expect(dockerfile).to include("BUNDLE_WITHOUT=development:test")
    expect(dockerfile).to include("HOME=/tmp/after-four-home")
    expect(dockerfile).to include("USER 10001:10001")
    expect(dockerfile).to include("HEALTHCHECK")
    expect(dockerfile).to include("script/restore_control_schema_install")
    expect(dockerfile).not_to match(/^COPY .*\b(?:spec|docs|tools)\b/)
    expect(dockerfile).not_to match(/(?:SECRET_KEY_BASE|DATABASE_URL)\s*=/)
  end

  it "does not attempt to write a schema dump from the immutable production image" do
    production = File.read(backend_root.join("config/environments/production.rb"))

    expect(production).to include("config.active_record.dump_schema_after_migration = false")
  end
end
