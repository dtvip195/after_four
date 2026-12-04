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
    authentication = services.fetch("authentication")
    edge = services.fetch("edge")

    expect(database).not_to have_key("ports")
    expect(database.fetch("networks")).to eq([ "data" ])
    expect(services.fetch("worker").fetch("networks")).to eq([ "data" ])
    expect(services.fetch("migration").fetch("networks")).to eq([ "data" ])
    expect(backend.fetch("networks")).to contain_exactly("edge", "data")
    expect(authentication.fetch("networks")).to contain_exactly("edge", "data")
    expect(backend).not_to have_key("ports")
    expect(authentication).not_to have_key("ports")
    expect(edge.fetch("networks")).to eq([ "edge" ])
    expect(edge.fetch("ports")).to eq([ "127.0.0.1:${AF_PROOF_PORT:-3000}:8080" ])
    expect(proof_compose.dig("networks", "data", "internal")).to be(true)
    expect(proof_compose.dig("networks", "edge", "internal")).to be(false)
  end

  it "separates provisioning, migration, and runtime credential inputs" do
    services = proof_compose.fetch("services")
    migration = services.fetch("migration")
    backend = services.fetch("backend")
    authentication = services.fetch("authentication")
    worker = services.fetch("worker")
    provisioning = services.fetch("provisioning")

    expect(migration.dig("environment", "MIGRATION_DATABASE_URL_FILE"))
      .to eq("/run/secrets/database_url_migration")
    expect(backend.dig("environment", "RUNTIME_DATABASE_URL_FILE"))
      .to eq("/run/secrets/database_url_runtime")
    expect(backend.dig("environment", "IDENTITY_AUTHENTICATION_DATABASE_URL_FILE")).to be_nil
    expect(worker.dig("environment", "RUNTIME_DATABASE_URL_FILE"))
      .to eq("/run/secrets/database_url_runtime")
    expect(worker.dig("environment", "IDENTITY_AUTHENTICATION_DATABASE_URL_FILE")).to be_nil
    expect(authentication.dig("environment", "IDENTITY_AUTHENTICATION_DATABASE_URL_FILE"))
      .to eq("/run/secrets/database_url_identity_authentication")
    expect(authentication.dig("environment", "RUNTIME_DATABASE_URL_FILE")).to be_nil
    expect(provisioning.dig("environment", "PROVISIONING_DATABASE_URL_FILE"))
      .to eq("/run/secrets/database_url_provisioning")
    expect(migration.dig("environment", "AFTER_FOUR_DATABASE_MODE")).to eq("migration")
    expect(migration.dig("environment", "AFTER_FOUR_MIGRATION_EXPECTED_DATABASE"))
      .to eq("${AF_PROOF_DATABASE:-after_four_proof}")
    expect(backend.dig("environment", "AFTER_FOUR_DATABASE_MODE")).to eq("runtime")
    expect(authentication.dig("environment", "AFTER_FOUR_DATABASE_MODE")).to eq("authentication")
    expect(backend.dig("environment", "AFTER_FOUR_PROCESS_ROLE")).to eq("runtime")
    expect(authentication.dig("environment", "AFTER_FOUR_PROCESS_ROLE")).to eq("authentication")
    expect(provisioning.dig("environment", "AFTER_FOUR_DATABASE_MODE")).to eq("provisioning")
    expect(provisioning.dig("environment", "SECRET_KEY_BASE_FILE")).to eq("")
    expect(migration.fetch("secrets")).to include("database_url_migration")
    expect(backend.fetch("secrets")).to contain_exactly("secret_key_base", "database_url_runtime")
    expect(worker.fetch("secrets")).to contain_exactly("secret_key_base", "database_url_runtime")
    expect(authentication.fetch("secrets"))
      .to contain_exactly("secret_key_base", "database_url_identity_authentication")
    expect(provisioning.fetch("secrets")).to eq([ "database_url_provisioning" ])
    expect(services.fetch("database").fetch("secrets")).to eq([ "database_bootstrap_password" ])
    expect(proof_compose.fetch("secrets")).to eq(
      {
        "database_bootstrap_password" => {
          "file" => "${AF_DATABASE_BOOTSTRAP_PASSWORD_FILE:?set AF_DATABASE_BOOTSTRAP_PASSWORD_FILE}"
        },
        "database_url_migration" => {
          "file" => "${AF_MIGRATION_DATABASE_URL_FILE:?set AF_MIGRATION_DATABASE_URL_FILE}"
        },
        "database_url_identity_authentication" => {
          "file" =>
            "${AF_IDENTITY_AUTHENTICATION_DATABASE_URL_FILE:?set AF_IDENTITY_AUTHENTICATION_DATABASE_URL_FILE}"
        },
        "database_url_provisioning" => {
          "file" => "${AF_PROVISIONING_DATABASE_URL_FILE:?set AF_PROVISIONING_DATABASE_URL_FILE}"
        },
        "database_url_runtime" => {
          "file" => "${AF_RUNTIME_DATABASE_URL_FILE:?set AF_RUNTIME_DATABASE_URL_FILE}"
        },
        "secret_key_base" => {
          "file" => "${AF_SECRET_KEY_BASE_FILE:?set AF_SECRET_KEY_BASE_FILE}"
        }
      }
    )
  end

  it "routes credential submission only to the isolated authentication process" do
    nginx = File.read(backend_root.join("config/production-proof-nginx.conf"))
    routes = File.read(backend_root.join("config/routes.rb"))

    expect(nginx).to include("POST:/api/v1/auth/session", "authentication:3000")
    expect(nginx).to include("backend:3000")
    expect(routes).to include('ENV.fetch("AFTER_FOUR_PROCESS_ROLE", "combined")')
    expect(routes).to include('post "session", to: "sessions#create"')
    expect(routes).to include('resource :session, only: %i[show destroy]')
  end

  it "stages file-backed proof secrets for the exact non-root service identities" do
    proof = File.read(backend_root.join("script/verify_deployment_topology"))

    expect(proof).to include('chown 999:999 /proof/database_bootstrap_password')
    expect(proof).to include(
      "chown 10001:10001 /proof/database_url_identity_authentication /proof/database_url_migration " \
        "/proof/database_url_provisioning /proof/database_url_runtime /proof/secret_key_base"
    )
    expect(proof).to include('chmod 0711 "$proof_directory"', 'chmod 0700 "$proof_directory"')
    expect(proof).to include(
      "chmod 0400 /proof/database_bootstrap_password /proof/database_url_identity_authentication " \
        "/proof/database_url_migration /proof/database_url_provisioning /proof/database_url_runtime " \
        "/proof/secret_key_base"
    )
    expect(proof).to include('--user 999:999', '--user 10001:10001')
    expect(proof).not_to match(/chmod 0?4[4-7][4-7]/)

    permission_events = [
      'chmod 0711 "$proof_directory"',
      "chown 999:999 /proof/database_bootstrap_password",
      "--user 10001:10001",
      "--user 999:999",
      'chmod 0700 "$proof_directory"',
      '"${compose[@]}" up --detach database'
    ].map { |event| proof.index(event) }
    expect(permission_events).to all(be_a(Integer))
    expect(permission_events).to eq(permission_events.sort)
  end

  it "drops application privileges and makes application roots read-only" do
    services = proof_compose.fetch("services")

    %w[backend authentication worker migration provisioning].each do |name|
      service = services.fetch(name)
      expect(service.fetch("user")).to eq("10001:10001"), name
      expect(service.fetch("read_only")).to be(true), name
      expect(service.fetch("cap_drop")).to eq([ "ALL" ]), name
      expect(service.fetch("security_opt")).to include("no-new-privileges:true"), name
      expect(service.fetch("tmpfs")).to include(a_string_starting_with("/app/tmp:")), name
      expect(service.fetch("tmpfs")).to include(a_string_starting_with("/app/log:")), name
    end


    edge = services.fetch("edge")
    expect(edge.fetch("read_only")).to be(true)
    expect(edge.fetch("cap_drop")).to eq([ "ALL" ])
    expect(edge.fetch("security_opt")).to include("no-new-privileges:true")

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
