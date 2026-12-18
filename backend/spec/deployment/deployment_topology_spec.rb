require "spec_helper"
require "erb"
require "pathname"
require "yaml"

RSpec.describe "deployment security topology" do
  let(:backend_root) { Pathname.new(__dir__).join("../..").expand_path }
  let(:repository_root) do
    Pathname.new(ENV.fetch("AFTER_FOUR_REPOSITORY_ROOT", backend_root.parent.to_s)).expand_path
  end
  let(:development_compose) do
    YAML.safe_load(File.read(backend_root.join("compose.yml")), aliases: true)
  end
  let(:full_stack_development_compose) do
    YAML.safe_load(File.read(repository_root.join("compose.yml")), aliases: true)
  end
  let(:proof_compose) do
    YAML.safe_load(File.read(backend_root.join("compose.production-proof.yml")), aliases: true)
  end

  it "keeps the active deployment entry point same-LAN-only" do
    deployment_guide = File.read(repository_root.join("DEPLOY.md"))
    stable_link = "docs/development/after_four_public_private_ingress_and_vpn_runbook.md"
    policy_text = deployment_guide.gsub(stable_link, "")

    expect(policy_text).to include(
      "same internal LAN",
      "No public, VPN, Tailscale, remote-network, or fallback Root route is authorized."
    )
    expect(policy_text).not_to match(/tailscale serve|approved tailscale|tailscale\/private/i)
    expect(policy_text).not_to match(/run the private probes only from the approved tailscale path/i)
  end

  it "keeps development host bindings on loopback and mounts Gate tooling read-only" do
    backend = development_compose.fetch("services").fetch("backend")
    database = development_compose.fetch("services").fetch("database")

    expect(backend.fetch("ports")).to eq([ "127.0.0.1:${BACKEND_PORT:-3000}:3000" ])
    expect(database.fetch("ports")).to eq([ "127.0.0.1:${POSTGRES_PORT:-55432}:5432" ])
    expect(backend.fetch("volumes")).to include("../tools:/tools:ro")
  end

  it "defines a complete loopback-only local website topology" do
    services = full_stack_development_compose.fetch("services")
    backend = services.fetch("backend")
    frontend = services.fetch("frontend")
    database = services.fetch("database")
    development_environment = File.read(backend_root.join("config/environments/development.rb"))

    expect(database.fetch("image")).to eq("postgres:18.7")
    expect(database.fetch("ports")).to eq([ "127.0.0.1:${POSTGRES_PORT:-55432}:5432" ])
    expect(database.dig("environment", "POSTGRES_DB")).to eq("after_four_development")
    expect(backend.fetch("ports")).to eq([ "127.0.0.1:${BACKEND_PORT:-3000}:3000" ])
    expect(backend.fetch("volumes")).to include("./tools:/tools:ro")
    expect(frontend.fetch("ports")).to eq([ "127.0.0.1:${FRONTEND_PORT:-5173}:5173" ])
    expect(frontend.dig("environment", "VITE_BACKEND_ORIGIN")).to eq("http://backend:3000")
    expect(development_environment).to include('config.hosts << "backend"')
    expect(frontend.fetch("volumes")).to include("frontend_node_modules:/app/node_modules")
    expect(frontend.dig("depends_on", "backend", "condition")).to eq("service_healthy")
  end

  it "uses an unpublished database and internal proof networks" do
    services = proof_compose.fetch("services")
    database = services.fetch("database")
    backend = services.fetch("backend")
    authentication = services.fetch("authentication")
    edge = services.fetch("edge")
    private_root_edge = services.fetch("private_root_edge")
    security_redis = services.fetch("security_rate_limit")

    expect(database).not_to have_key("ports")
    expect(security_redis).not_to have_key("ports")
    expect(database.fetch("networks")).to eq([ "data" ])
    expect(security_redis.fetch("networks")).to eq([ "data" ])
    expect(services.fetch("worker").fetch("networks")).to eq([ "data" ])
    expect(services.fetch("migration").fetch("networks")).to eq([ "data" ])
    expect(backend.fetch("networks")).to contain_exactly("public_edge", "private_root", "data")
    expect(authentication.fetch("networks")).to contain_exactly("public_edge", "data")
    expect(backend).not_to have_key("ports")
    expect(authentication).not_to have_key("ports")
    expect(edge.fetch("networks")).to contain_exactly("public_ingress", "public_edge")
    expect(edge.fetch("ports")).to eq([ "127.0.0.1:${AF_PROOF_PORT:-3000}:8080" ])
    expect(private_root_edge.fetch("networks"))
      .to contain_exactly("private_ingress", "private_root")
    expect(private_root_edge.fetch("ports"))
      .to eq([ "127.0.0.1:${AF_PROOF_PRIVATE_ROOT_PORT:-3001}:8080" ])
    expect(private_root_edge.fetch("secrets"))
      .to contain_exactly("private_root_tls_certificate", "private_root_tls_private_key")
    expect(proof_compose.dig("networks", "data", "internal")).to be(true)
    expect(proof_compose.dig("networks", "public_edge", "internal")).to be(true)
    expect(proof_compose.dig("networks", "private_root", "internal")).to be(true)
    expect(proof_compose.dig("networks", "private_ingress", "internal")).to be(false)
    expect(proof_compose.dig("networks", "public_ingress", "internal")).to be(false)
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
    expect(worker.dig("healthcheck", "test")).to eq(
      [ "CMD", "bin/container-entrypoint", "bin/rails", "runner", "script/solid_queue_healthcheck" ]
    )
    expect(authentication.dig("environment", "IDENTITY_AUTHENTICATION_DATABASE_URL_FILE"))
      .to eq("/run/secrets/database_url_identity_authentication")
    expect(authentication.dig("environment", "RUNTIME_DATABASE_URL_FILE")).to be_nil
    expect(backend.dig("environment", "REDIS_SECURITY_URL_FILE"))
      .to eq("/run/secrets/security_redis_url")
    expect(authentication.dig("environment", "REDIS_SECURITY_URL_FILE"))
      .to eq("/run/secrets/security_redis_url")
    expect(worker.dig("environment", "REDIS_SECURITY_URL_FILE"))
      .to eq("/run/secrets/security_redis_url")
    expect(migration.dig("environment", "REDIS_SECURITY_URL_FILE"))
      .to eq("/run/secrets/security_redis_url")
    encryption_secret_names = %w[
      active_record_encryption_primary_key
      active_record_encryption_deterministic_key
      active_record_encryption_key_derivation_salt
    ]
    encryption_secret_names.each do |name|
      environment_name = "#{name.upcase}_FILE"
      expected_path = "/run/secrets/#{name}"

      expect(backend.dig("environment", environment_name)).to eq(expected_path)
      expect(authentication.dig("environment", environment_name)).to eq(expected_path)
      expect(worker.dig("environment", environment_name)).to eq(expected_path)
      expect(migration.dig("environment", environment_name)).to eq(expected_path)
    end
    platform_root_secret_names = %w[
      platform_root_ingress_signing_key
      platform_root_pin_pepper
      platform_root_pin_reset_verifier_key
      platform_root_totp_recovery_verifier_key
    ]
    expect(backend.dig("environment", "PLATFORM_ROOT_AUTHENTICATION_ENABLED")).to eq("true")
    platform_root_secret_names.each do |name|
      expect(backend.dig("environment", "#{name.upcase}_FILE")).to eq("/run/secrets/#{name}")
      expect(backend.fetch("secrets")).to include(name)
      expect(authentication.fetch("secrets")).not_to include(name)
      expect(worker.fetch("secrets")).not_to include(name)
      expect(migration.fetch("secrets")).not_to include(name)
    end
    expect(provisioning.dig("environment", "PROVISIONING_DATABASE_URL_FILE"))
      .to eq("/run/secrets/database_url_provisioning")
    expect(migration.dig("environment", "AFTER_FOUR_DATABASE_MODE")).to eq("migration")
    expect(migration.dig("environment", "AFTER_FOUR_MIGRATION_EXPECTED_DATABASE"))
      .to eq("${AF_PROOF_DATABASE:-after_four_proof}")
    expect(migration.dig("depends_on", "security_rate_limit", "condition")).to eq("service_healthy")
    expect(backend.dig("environment", "AFTER_FOUR_DATABASE_MODE")).to eq("runtime")
    expect(authentication.dig("environment", "AFTER_FOUR_DATABASE_MODE")).to eq("authentication")
    expect(backend.dig("environment", "AFTER_FOUR_PROCESS_ROLE")).to eq("runtime")
    expect(authentication.dig("environment", "AFTER_FOUR_PROCESS_ROLE")).to eq("authentication")
    expect(provisioning.dig("environment", "AFTER_FOUR_DATABASE_MODE")).to eq("provisioning")
    expect(provisioning.dig("environment", "SECRET_KEY_BASE_FILE")).to eq("")
    expect(migration.fetch("secrets")).to include("database_url_migration")
    expect(backend.fetch("secrets")).to contain_exactly(
      "secret_key_base", "database_url_runtime",
      "platform_notification_encryption_keys", "platform_notification_digest_key",
      "security_redis_url", *encryption_secret_names, *platform_root_secret_names
    )
    expect(worker.fetch("secrets")).to contain_exactly(
      "secret_key_base", "database_url_runtime",
      "platform_notification_encryption_keys", "platform_notification_digest_key",
      "security_redis_url", *encryption_secret_names
    )
    expect(authentication.fetch("secrets"))
      .to contain_exactly(
        "secret_key_base", "database_url_identity_authentication", "security_redis_url",
        *encryption_secret_names
      )
    expect(provisioning.fetch("secrets")).to eq([ "database_url_provisioning" ])
    expect(services.fetch("database").fetch("secrets")).to eq([ "database_bootstrap_password" ])
    expect(services.fetch("security_rate_limit").fetch("secrets")).to eq([ "security_redis_password" ])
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
        },
        "active_record_encryption_primary_key" => {
          "file" =>
            "${AF_ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE:?set AF_ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE}"
        },
        "active_record_encryption_deterministic_key" => {
          "file" =>
            "${AF_ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY_FILE:?set " \
              "AF_ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY_FILE}"
        },
        "active_record_encryption_key_derivation_salt" => {
          "file" =>
            "${AF_ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT_FILE:?set " \
              "AF_ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT_FILE}"
        },
        "platform_root_ingress_signing_key" => {
          "file" =>
            "${AF_PLATFORM_ROOT_INGRESS_SIGNING_KEY_FILE:?set " \
              "AF_PLATFORM_ROOT_INGRESS_SIGNING_KEY_FILE}"
        },
        "platform_root_pin_pepper" => {
          "file" => "${AF_PLATFORM_ROOT_PIN_PEPPER_FILE:?set AF_PLATFORM_ROOT_PIN_PEPPER_FILE}"
        },
        "platform_root_pin_reset_verifier_key" => {
          "file" =>
            "${AF_PLATFORM_ROOT_PIN_RESET_VERIFIER_KEY_FILE:?set " \
              "AF_PLATFORM_ROOT_PIN_RESET_VERIFIER_KEY_FILE}"
        },
        "platform_root_totp_recovery_verifier_key" => {
          "file" =>
            "${AF_PLATFORM_ROOT_TOTP_RECOVERY_VERIFIER_KEY_FILE:?set " \
              "AF_PLATFORM_ROOT_TOTP_RECOVERY_VERIFIER_KEY_FILE}"
        },
        "platform_notification_encryption_keys" => {
          "file" =>
            "${AF_PLATFORM_NOTIFICATION_ENCRYPTION_KEYS_FILE:?set AF_PLATFORM_NOTIFICATION_ENCRYPTION_KEYS_FILE}"
        },
        "platform_notification_digest_key" => {
          "file" =>
            "${AF_PLATFORM_NOTIFICATION_DIGEST_KEY_FILE:?set AF_PLATFORM_NOTIFICATION_DIGEST_KEY_FILE}"
        },
        "security_redis_password" => {
          "file" => "${AF_SECURITY_REDIS_PASSWORD_FILE:?set AF_SECURITY_REDIS_PASSWORD_FILE}"
        },
        "security_redis_url" => {
          "file" => "${AF_SECURITY_REDIS_URL_FILE:?set AF_SECURITY_REDIS_URL_FILE}"
        },
        "private_root_tls_certificate" => {
          "file" => "${AF_PRIVATE_ROOT_TLS_CERTIFICATE_FILE:?set AF_PRIVATE_ROOT_TLS_CERTIFICATE_FILE}"
        },
        "private_root_tls_private_key" => {
          "file" => "${AF_PRIVATE_ROOT_TLS_PRIVATE_KEY_FILE:?set AF_PRIVATE_ROOT_TLS_PRIVATE_KEY_FILE}"
        }
      }
    )
  end

  it "routes business credential submission to authentication and direct-record privileged identity to runtime" do
    nginx = File.read(backend_root.join("config/public-edge-nginx.conf.template"))
    private_nginx = File.read(backend_root.join("config/private-root-edge-nginx.conf.template"))
    routes = File.read(backend_root.join("config/routes.rb"))

    expect(nginx).to include(
      "POST:/api/v1/auth/session",
      "POST:/api/v1/mobile/session",
      "authentication:3000"
    )
    expect(nginx).not_to include(
      "GET:/api/v1/mobile/session",
      "DELETE:/api/v1/mobile/session"
    )
    expect(nginx).not_to include("/api/v1/auth/migration/webauthn")
    expect(nginx).not_to include("POST:/api/v1/owner/")
    expect(nginx).not_to include("POST:/api/v1/workforce-")
    expect(private_nginx).not_to include('"authentication:3000"')
    expect(nginx).to include("backend:3000")
    expect(routes).to include('ENV.fetch("AFTER_FOUR_PROCESS_ROLE", "combined")')
    expect(routes).to include('post "session", to: "sessions#create"')
    expect(routes).to include('resource :session, only: %i[show destroy]')
    expect(routes).to include(
      'post "platform/root/authentication/verification", to: "platform_root_authentication#authentication_verify"'
    )
    expect(routes).not_to include('post "platform/root/authentication/options"')
    expect(routes).to include(
      'post "owner/authentication/verification", to: "owner_authentication#authentication_verify"'
    )
    expect(routes).not_to include('post "owner/authentication/options"')
    expect(nginx).to include(
      "location /api/",
      "root /usr/share/nginx/public;",
      "index index.html;",
      "location = / {",
      "try_files /index.html =404;"
    )
    expect(nginx).not_to include("try_files $uri /index.html")
  end

  it "builds and validates the frontend edge before the expensive application proof" do
    nginx = File.read(backend_root.join("config/public-edge-nginx.conf.template"))
    proof = File.read(backend_root.join("script/verify_deployment_topology"))

    expect(nginx).to include("map_hash_bucket_size 128;")
    edge_build = proof.index('"${compose[@]}" build edge')
    validation = proof.index('"${compose[@]}" run --rm --no-deps edge nginx -t')
    application_build = proof.index('"${compose[@]}" build backend')

    expect(edge_build).to be_a(Integer)
    expect(validation).to be_a(Integer)
    expect(application_build).to be_a(Integer)
    expect(edge_build).to be < validation
    expect(validation).to be < application_build
    expect(proof).to include(
      'probe_edge_endpoint "/health/edge"',
      'probe_edge_endpoint "/health/ready"',
      'wait_for_service_health edge',
      'wait_for_service_health private_root_edge',
      'verify_plane_specific_frontend_artifacts',
      'expect_process_route "$authentication_container"',
      'expect_process_route "$backend_container"',
      '[[ "$actual" == "api/v1/errors" ]] && actual="missing"',
      'expect_post_status 401 "$proof_port"',
      'http://private_root_edge:8081/health/private-edge',
      'X-After-Four-Ingress-Plane: private-root',
      'http://backend:3000/api/v1/platform/root/session'
    )
  end

  it "uses HTTPS for the private Root proof endpoint and its browser trust origin" do
    proof = File.read(backend_root.join("script/verify_deployment_topology"))

    expect(proof).to include('export BROWSER_ORIGIN="https://pos.after-four.invalid"')
    expect(proof).to include('export PLATFORM_ROOT_BROWSER_ORIGIN="https://root.after-four.invalid"')
    expect(proof).to include('openssl req -x509 -newkey rsa:2048')
    expect(proof).to include('--cacert "$proof_directory/private_root_tls_certificate.pem"')
    expect(proof).to include('"https://${host}:${port}${path}"')
    expect(proof).to include('--header "Host: pos.after-four.invalid"')
    expect(proof).to include(
      '! grep -R -E "/api/v1/(owner|workforce)/|after_four_(owner_)?csrf" '
    )
    expect(File.read(backend_root.join("config/public-edge-nginx.conf.template")))
      .to include("proxy_set_header X-Forwarded-Proto https;")
  end

  it "stages file-backed proof secrets for the exact non-root service identities" do
    proof = File.read(backend_root.join("script/verify_deployment_topology"))

    expect(proof).to include(
      'chown 999:999 /proof/database_bootstrap_password',
      'chown 999:1000 /proof/security_redis_password',
      'chown 101:101 /proof/private_root_tls_certificate.pem /proof/private_root_tls_private_key.pem',
      'chmod 0444 /proof/private_root_tls_certificate.pem',
      'chmod 0400 /proof/private_root_tls_private_key.pem'
    )
    application_secret_paths = %w[
      active_record_encryption_deterministic_key
      active_record_encryption_key_derivation_salt
      active_record_encryption_primary_key
      database_url_identity_authentication
      database_url_migration
      database_url_provisioning
      database_url_runtime
      secret_key_base
      platform_notification_encryption_keys
      platform_notification_digest_key
      platform_root_ingress_signing_key
      platform_root_pin_pepper
      platform_root_pin_reset_verifier_key
      platform_root_totp_recovery_verifier_key
      security_redis_url
    ].map { |name| "/proof/#{name}" }
    expect(proof).to include("chown 10001:10001 #{application_secret_paths.join(' ')}")
    expect(proof).to include('chmod 0711 "$proof_directory"', 'chmod 0700 "$proof_directory"')
    expected_mode_paths = application_secret_paths.first(3) +
      [ "/proof/database_bootstrap_password" ] + application_secret_paths[3...-1] +
      [ "/proof/security_redis_password", "/proof/security_redis_url" ]
    expect(proof).to include("chmod 0400 #{expected_mode_paths.join(' ')}")
    expect(proof).to include('--user 999:999', '--user 999:1000', '--user 10001:10001')
    non_certificate_permission_lines = proof.lines.reject do |line|
      line.include?('chmod 0444 /proof/private_root_tls_certificate.pem')
    end
    expect(non_certificate_permission_lines.join).not_to match(/chmod 0?4[4-7][4-7]/)
    expect(proof.scan("bin/container-entrypoint bin/rails runner").length).to be >= 2

    permission_events = [
      'chmod 0711 "$proof_directory"',
      "chown 999:999 /proof/database_bootstrap_password",
      "chown 999:1000 /proof/security_redis_password",
      "--user 10001:10001",
      "--user 999:999",
      "--user 999:1000",
      'chmod 0700 "$proof_directory"',
      '"${compose[@]}" up --detach database security_rate_limit'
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

    security_redis = services.fetch("security_rate_limit")
    expect(security_redis.fetch("image")).to eq("redis:8.10.4-alpine3.23")
    expect(security_redis.fetch("user")).to eq("999:1000")
    expect(security_redis.fetch("read_only")).to be(true)
    expect(security_redis.fetch("cap_drop")).to eq([ "ALL" ])
    expect(security_redis.fetch("security_opt")).to include("no-new-privileges:true")
    expect(security_redis.fetch("command").join("\n")).to include('appendonly no', 'save ""')
  end

  it "builds a multi-stage non-root runtime without test source" do
    dockerfile = File.read(backend_root.join("Dockerfile.production"))

    expect(dockerfile.scan(/^FROM /).length).to eq(2)
    expect(dockerfile).to include("FROM ${RUBY_IMAGE} AS build", "FROM ${RUBY_IMAGE} AS runtime")
    expect(dockerfile).to include("BUNDLE_WITHOUT=development:test")
    expect(dockerfile).to include("HOME=/tmp/after-four-home")
    expect(dockerfile).to include("USER 10001:10001")
    expect(dockerfile).to include("HEALTHCHECK")
    expect(dockerfile).to include("ENV.fetch('HEALTHCHECK_HOST')", "'X-Forwarded-Proto' => 'https'")
    expect(dockerfile).to include("script/restore_control_schema_install", "script/solid_queue_healthcheck")
    expect(dockerfile).not_to match(/^COPY .*\b(?:spec|docs|tools)\b/)
    expect(dockerfile).not_to match(/(?:SECRET_KEY_BASE|DATABASE_URL)\s*=/)
  end

  it "builds frontend assets separately from the unprivileged production edge" do
    dockerfile = File.read(repository_root.join("frontend/Dockerfile.production"))
    edge = proof_compose.fetch("services").fetch("edge")

    expect(edge.dig("build", "context")).to eq("..")
    expect(edge.dig("build", "dockerfile")).to eq("frontend/Dockerfile.production")
    expect(edge.fetch("image")).to eq("after-four-frontend:security-proof")
    expect(dockerfile.scan(/^FROM /).length).to eq(4)
    expect(dockerfile).to include(
      "FROM ${NODE_IMAGE} AS dependencies",
      "FROM dependencies AS public_build",
      "FROM dependencies AS private_root_build",
      "FROM ${NGINX_IMAGE} AS runtime"
    )
    expect(dockerfile).to include(
      "NODE_ENV=production", "RUN npm ci --include=dev",
      "RUN VITE_APPLICATION_PLANE=public npm run build",
      "RUN VITE_APPLICATION_PLANE=private-root npm run build"
    )
    expect(dockerfile).to include(
      "COPY --from=public_build /app/dist /usr/share/nginx/public",
      "COPY --from=private_root_build /app/dist /usr/share/nginx/private-root"
    )
    expect(dockerfile).to include("USER 101:101", "HEALTHCHECK")
    expect(dockerfile).to include('--header="Host: $PUBLIC_APPLICATION_HOST"')
    expect(dockerfile).not_to match(/(?:SECRET|TOKEN|PASSWORD)\s*=/)
  end

  it "does not attempt to write a schema dump from the immutable production image" do
    production = File.read(backend_root.join("config/environments/production.rb"))

    expect(production).to include("config.active_record.dump_schema_after_migration = false")
    expect(production).to include('config.hosts = allowed_hosts', '"X-Frame-Options" => "DENY"')
  end

  it "renders the production database configuration without test-only connection variables" do
    database_yml = File.read(backend_root.join("config/database.yml"))
    production_environment = {
      "RAILS_ENV" => "production",
      "AFTER_FOUR_DATABASE_MODE" => "migration",
      "MIGRATION_DATABASE_URL" => "postgresql://migration:proof@database/after_four_proof",
      "MIGRATION_OBJECT_OWNER_ROLE" => "after_four_object_owner"
    }

    rendered = with_environment(production_environment) { ERB.new(database_yml).result }
    configuration = YAML.safe_load(rendered, aliases: true)

    expect(configuration.dig("production", "url"))
      .to eq(production_environment.fetch("MIGRATION_DATABASE_URL"))
    expect(configuration.dig("test", "host")).to be_nil
  end

  def with_environment(overrides)
    names = overrides.keys + %w[POSTGRES_HOST POSTGRES_PORT POSTGRES_USER POSTGRES_PASSWORD]
    original = names.to_h { |name| [ name, ENV[name] ] }
    names.each { |name| ENV.delete(name) }
    overrides.each { |name, value| ENV[name] = value }
    yield
  ensure
    original.each do |name, value|
      value.nil? ? ENV.delete(name) : ENV[name] = value
    end
  end
end
