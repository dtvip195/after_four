require "spec_helper"
require "fileutils"
require "open3"
require "pathname"
require "tmpdir"
require "yaml"

RSpec.describe "public/private production ingress" do
  let(:backend_root) { Pathname.new(__dir__).join("../..").expand_path }
  let(:repository_root) { backend_root.parent }
  let(:public_nginx) { File.read(backend_root.join("config/public-edge-nginx.conf.template")) }
  let(:private_nginx) { File.read(backend_root.join("config/private-root-edge-nginx.conf.template")) }
  let(:windows_compose) do
    YAML.safe_load(File.read(repository_root.join("deploy/windows/compose.yml")), aliases: true)
  end
  let(:windows_email_override) do
    YAML.safe_load(File.read(repository_root.join("deploy/windows/compose.email.yml")), aliases: true)
  end

  def execute_restore_guard(command, url)
    Dir.mktmpdir("after-four-restore-guard") do |directory|
      secret_path = File.join(directory, "database_url_restore")
      bin_path = File.join(directory, "bin")
      FileUtils.mkdir(bin_path)
      File.write(secret_path, "#{url}\n")
      File.write(File.join(bin_path, "pg_restore"), "#!/bin/sh\nexit 0\n")
      File.chmod(0o700, File.join(bin_path, "pg_restore"))
      executable_command = command.gsub("$$", "$")
        .gsub("/run/secrets/database_url_restore", secret_path)
      _output, _error, status = Open3.capture3(
        {
          "PATH" => "#{bin_path}:#{ENV.fetch("PATH")}",
          "AF_RESTORE_DATABASE_NAME" => "after_four_recovery",
          "AF_RESTORE_DATABASE_USER" => "after_four_restore"
        },
        "sh", "-ec", executable_command
      )
      status.exitstatus
    end
  end

  it "fails closed for Platform Root routes at the public edge" do
    expect(public_nginx).to include("server_name ${PUBLIC_APPLICATION_HOST};")
    expect(public_nginx).to include("location ~* ^/platform(?:/|$)")
    expect(public_nginx).to include("location ~* ^/api/v1/platform(?:/|$)")
    expect(public_nginx.scan("return 404;").length).to be >= 2
    expect(public_nginx).to include("proxy_set_header X-After-Four-Ingress-Plane public;")
    expect(public_nginx).to include(
      '"POST:/api/v1/mobile/session" "authentication:3000";'
    )
    expect(public_nginx).to include('Strict-Transport-Security "max-age=31536000" always')
    expect(public_nginx).to include("root /usr/share/nginx/public;")
    expect(public_nginx).to include("set_real_ip_from ${PUBLIC_TUNNEL_PROXY_CIDR};")
    expect(public_nginx).to include("real_ip_header CF-Connecting-IP;")
    expect(public_nginx).to include("proxy_set_header X-Forwarded-For $remote_addr;")
    expect(public_nginx).not_to include("$proxy_add_x_forwarded_for")
    expect(public_nginx).to include("log_format after_four_json escape=json", '"uri":"$uri"')
    expect(public_nginx).to include('Referrer-Policy "no-referrer"')
    expect(public_nginx).not_to include("$request_uri", "$http_referer")
    expect(public_nginx).to include(
      "client_max_body_size 2m;", "client_header_timeout 10s;",
      "proxy_connect_timeout 5s;", "proxy_read_timeout 30s;"
    )
    expect(public_nginx).to match(/server_name\s+_;[\s\S]*return 444;/)
  end

  it "allows only Platform Root surfaces at the private edge" do
    expect(private_nginx).to include("server_name ${PRIVATE_ROOT_HOST};")
    expect(private_nginx).to include("location ~ ^/platform/(?:bootstrap|recovery|sign-in|administration")
    expect(private_nginx).to include("location ~* ^/api/v1/platform(?:/|$)")
    expect(private_nginx).to include("proxy_set_header X-After-Four-Ingress-Plane private-root;")
    %w[ID Timestamp Nonce Proof].each do |suffix|
      expect(private_nginx).to include("proxy_set_header X-After-Four-Device-#{suffix} \"\";")
    end
    expect(private_nginx).to include('Strict-Transport-Security "max-age=31536000" always')
    expect(private_nginx).to include("root /usr/share/nginx/private-root;")
    expect(private_nginx).to include("listen 8080 ssl;")
    expect(private_nginx).to include(
      "ssl_certificate /run/secrets/private_root_tls_certificate;",
      "ssl_certificate_key /run/secrets/private_root_tls_private_key;",
      "ssl_protocols TLSv1.2 TLSv1.3;"
    )
    expect(private_nginx).to include("${PRIVATE_ROOT_LAN_CIDR} 1;")
    expect(private_nginx).to include("if ($after_four_lan_client = 0) { return 404; }")
    expect(private_nginx).to include("proxy_set_header X-Forwarded-For $remote_addr;")
    expect(private_nginx).not_to include("proxy_protocol", "$proxy_protocol_addr")
    expect(private_nginx).not_to include("$proxy_add_x_forwarded_for")
    expect(private_nginx).to include("log_format after_four_json escape=json", '"uri":"$uri"')
    expect(private_nginx).to include('Referrer-Policy "no-referrer"')
    expect(private_nginx).not_to include("$request_uri", "$http_referer")
    expect(private_nginx).to include(
      "client_max_body_size 1m;", "client_header_timeout 10s;",
      "proxy_connect_timeout 5s;", "proxy_read_timeout 30s;"
    )
    expect(private_nginx).to match(/location \/ \{[\s\S]*return 404;/)
    expect(private_nginx).to match(/server_name\s+_;[\s\S]*return 444;/)
  end

  it "keeps data services private and gives the tunnel no route to the private edge" do
    services = windows_compose.fetch("services")
    database = services.fetch("database")
    redis = services.fetch("security_rate_limit")
    public_edge = services.fetch("public_edge")
    private_edge = services.fetch("private_root_edge")
    tunnel = services.fetch("cloudflared")

    expect(database).not_to have_key("ports")
    expect(redis).not_to have_key("ports")
    expect(public_edge).not_to have_key("ports")
    expect(private_edge.fetch("ports")).to eq(
      [ "${AF_PRIVATE_ROOT_LAN_BIND_ADDRESS:?set AF_PRIVATE_ROOT_LAN_BIND_ADDRESS}:" \
        "${AF_PRIVATE_ROOT_EDGE_PORT:-8443}:8080" ]
    )
    expect(private_edge.dig("environment", "PRIVATE_ROOT_LAN_CIDR"))
      .to eq("${AF_PRIVATE_ROOT_LAN_CIDR:?set AF_PRIVATE_ROOT_LAN_CIDR}")
    expect(private_edge.fetch("secrets"))
      .to contain_exactly("private_root_tls_certificate", "private_root_tls_private_key")
    expect(windows_compose.dig("secrets", "private_root_tls_certificate", "file"))
      .to eq("${AF_PRIVATE_ROOT_TLS_CERTIFICATE_FILE:-./secrets/private_root_tls_certificate.pem}")
    expect(windows_compose.dig("secrets", "private_root_tls_private_key", "file"))
      .to eq("${AF_PRIVATE_ROOT_TLS_PRIVATE_KEY_FILE:-./secrets/private_root_tls_private_key.pem}")
    expect(tunnel.fetch("networks")).to eq([ "public_ingress" ])
    expect(private_edge.fetch("networks")).not_to include("public_ingress")
    expect(private_edge.fetch("networks")).to contain_exactly("private_ingress", "private_root")
    expect(public_edge.fetch("networks")).to contain_exactly("public_ingress", "public_application")
    expect(services.fetch("backend").fetch("networks"))
      .to contain_exactly("public_application", "private_root", "data")
    expect(services.fetch("authentication").fetch("networks"))
      .to contain_exactly("public_application", "data")
    expect(database.fetch("networks")).to eq([ "data" ])
    expect(redis.fetch("networks")).to eq([ "data" ])
    expect(windows_compose.dig("networks", "data", "internal")).to be(true)
    expect(windows_compose.dig("networks", "private_root", "internal")).to be(true)
    expect(windows_compose.dig("networks", "private_ingress", "internal")).to be(false)
    expect(services.fetch("worker").fetch("networks")).to eq([ "data" ])
    expect(windows_compose.fetch("networks")).not_to have_key("provider_egress")
    expect(windows_email_override.dig("services", "worker", "networks"))
      .to contain_exactly("data", "provider_egress")
    expect(windows_email_override.dig("networks", "provider_egress", "internal")).to be(false)
    default_subnets = windows_compose.fetch("networks").values.filter_map do |network|
      network.dig("ipam", "config", 0, "subnet")
    end
    default_subnets << windows_email_override.dig("networks", "provider_egress", "ipam", "config", 0, "subnet")
    expect(default_subnets).not_to include(nil)
    expect(default_subnets.uniq).to eq(default_subnets)
    expect(services.dig("backend", "environment", "TRUSTED_PROXY_CIDRS")).to eq(
      "${AF_PUBLIC_APPLICATION_PROXY_CIDR:-172.28.0.0/24}," \
        "${AF_PRIVATE_ROOT_PROXY_CIDR:-172.28.3.0/24}"
    )
    expect(services.dig("backend", "environment", "PRIVATE_ROOT_PROXY_CIDRS"))
      .to eq("${AF_PRIVATE_ROOT_PROXY_CIDR:-172.28.3.0/24}")

    %w[
      public_edge private_root_edge cloudflared backend authentication worker
      database security_rate_limit recovery_database
    ].each do |name|
      expect(services.fetch(name).fetch("logging")).to eq(
        "driver" => "json-file",
        "options" => {
          "max-size" => "${AF_LOG_MAX_SIZE:-10m}",
          "max-file" => "${AF_LOG_MAX_FILES:-5}"
        }
      ), name
    end
  end

  it "runs immutable published images without repository source mounts" do
    services = windows_compose.fetch("services")

    %w[
      backend authentication worker migration provisioning backup restore
      public_edge private_root_edge
    ].each do |name|
      service = services.fetch(name)
      expect(service).to have_key("image"), name
      expect(service).not_to have_key("build"), name
      expect(Array(service["volumes"])).to be_empty, name
    end

    frontend_dockerfile = File.read(repository_root.join("frontend/Dockerfile.production"))
    expect(frontend_dockerfile).to include(
      "VITE_APPLICATION_PLANE=public npm run build",
      "VITE_APPLICATION_PLANE=private-root npm run build",
      "COPY --from=public_build /app/dist /usr/share/nginx/public",
      "COPY --from=private_root_build /app/dist /usr/share/nginx/private-root",
      "COPY backend/config/public-edge-nginx.conf.template /etc/nginx/templates/default.conf.template",
      "COPY backend/config/private-root-edge-nginx.conf.template " \
        "/opt/after-four/nginx/private/default.conf.template"
    )
    expect(services.dig("private_root_edge", "environment", "NGINX_ENVSUBST_TEMPLATE_DIR"))
      .to eq("/opt/after-four/nginx/private")
    expect(services.dig("worker", "healthcheck", "test")).to eq(
      [ "CMD", "bin/container-entrypoint", "bin/rails", "runner", "script/solid_queue_healthcheck" ]
    )
    expect(services.dig("backend", "environment", "RESEND_API_KEY_FILE")).to be_nil
    expect(services.dig("backend", "environment", "PLATFORM_EMAIL_PROCESS_ROLE")).to eq("webhook")
    expect(services.dig("worker", "environment", "PLATFORM_EMAIL_PROCESS_ROLE")).to eq("delivery")
    expect(services.fetch("backend").fetch("secrets")).not_to include("resend_api_key")
    expect(windows_email_override.dig("services", "backend", "environment", "RESEND_API_KEY_FILE"))
      .to be_nil
    expect(windows_email_override.dig("services", "backend", "environment", "RESEND_WEBHOOK_SIGNING_SECRET_FILE"))
      .to eq("/run/secrets/resend_webhook_signing_secret")
    expect(windows_email_override.dig("services", "worker", "environment", "RESEND_API_KEY_FILE"))
      .to eq("/run/secrets/resend_api_key")
    expect(windows_email_override.dig("services", "worker", "environment", "RESEND_WEBHOOK_SIGNING_SECRET_FILE"))
      .to be_nil
    expect(windows_email_override.fetch("secrets").keys)
      .to contain_exactly("resend_api_key", "resend_webhook_signing_secret")
    entrypoint = File.read(repository_root.join("backend/bin/container-entrypoint"))
    expect(entrypoint).to include(
      'email_process_role="${PLATFORM_EMAIL_PROCESS_ROLE:-combined}"',
      '[ "$email_process_role" = "delivery" ]',
      '[ "$email_process_role" = "webhook" ]'
    )

    public_entry = File.read(repository_root.join("frontend/src/main-public.tsx"))
    private_entry = File.read(repository_root.join("frontend/src/main-private-root.tsx"))
    expect(public_entry).to include("PublicApp")
    expect(public_entry).not_to include("PlatformAuthProvider", "PlatformRootApp")
    expect(private_entry).to include("PlatformAuthProvider", "PlatformRootApp")
    expect(private_entry).not_to include(
      'import { AuthProvider }', 'import { OwnerAuthProvider }', 'import { PublicApp }'
    )

    webauthn_initializer = File.read(repository_root.join("backend/config/initializers/platform_webauthn.rb"))
    expect(webauthn_initializer).to include(
      "parsed.userinfo.nil?",
      "parsed.query.nil?",
      "parsed.fragment.nil?",
      '"PLATFORM_WEBAUTHN_ORIGINS"',
      '"PLATFORM_WEBAUTHN_RP_ID"',
      'name: "AFTER FOUR Platform Administration"'
    )
    expect(webauthn_initializer).not_to include("BUSINESS_WEBAUTHN")
  end

  it "prepares least-privilege encrypted backup and isolated restore commands" do
    services = windows_compose.fetch("services")
    backup = services.fetch("backup")
    restore = services.fetch("restore")
    recovery_database = services.fetch("recovery_database")
    script = File.read(repository_root.join("deploy/windows/scripts/backup.sh"))
    recovery_script = File.read(
      repository_root.join("deploy/windows/scripts/initialize-recovery-target.ps1")
    )
    role_password_script = File.read(
      repository_root.join("deploy/windows/scripts/configure-database-role-passwords.ps1")
    )

    expect(backup.fetch("profiles")).to eq([ "operations" ])
    expect(backup.fetch("logging")).to eq("driver" => "none")
    expect(backup.fetch("secrets")).to eq([ "database_url_backup" ])
    expect(backup.fetch("networks")).to eq([ "data" ])
    expect(backup.fetch("command").join).to include("pg_dump", "--format=custom", "--no-owner", "--no-acl")
    expect(restore.fetch("profiles")).to eq([ "recovery" ])
    expect(restore.fetch("secrets")).to eq([ "database_url_restore" ])
    expect(restore.fetch("command").join).to include("pg_restore", "--exit-on-error", "--single-transaction")
    expect(restore.fetch("networks")).to eq([ "recovery" ])
    expect(restore.dig("depends_on", "recovery_database", "condition")).to eq("service_healthy")
    expect(restore.fetch("command").join).to include(
      "@recovery_database:5432", "restore URL is not bound to the isolated recovery database"
    )
    expect(recovery_database.fetch("profiles")).to eq([ "recovery" ])
    expect(recovery_database.fetch("networks")).to eq([ "recovery" ])
    expect(recovery_database).not_to have_key("ports")
    expect(recovery_database.fetch("volumes"))
      .to eq([ "postgres_recovery_data:/var/lib/postgresql" ])
    expect(windows_compose.dig("networks", "recovery", "internal")).to be(true)
    expect(script).to include(
      "age --recipient", "restic backup", "restic check", ".partial",
      "format=after-four-logical-backup-v1", "migration_head=", "restic-snapshot.json"
    )
    expect(script).not_to include("database_url_runtime", "database_url_migration")
    expect(recovery_script).to include(
      "Recovery database name must differ from the live database name.",
      "@recovery_database:5432/", "Refusing to overwrite an existing recovery target secret."
    )
    expect(role_password_script).to match(/BEGIN;[\s\S]+ALTER ROLE[\s\S]+COMMIT;/)
    expect(role_password_script.index("BEGIN;")).to be < role_password_script.index("ALTER ROLE")
    expect(role_password_script.index("COMMIT;")).to be <
      role_password_script.index("Write-NewSecret 'database_url_migration'")
  end

  it "keeps Windows secret tooling fail-closed and checkout-safe" do
    script_paths = %w[
      initialize-secrets.ps1
      configure-database-role-passwords.ps1
      initialize-recovery-target.ps1
    ].map { |name| repository_root.join("deploy/windows/scripts", name) }

    script_paths.each do |path|
      script = File.read(path)

      expect(script).to include("icacls.exe", "if ($LASTEXITCODE -ne 0)")
      expect(script.index("if ($LASTEXITCODE -ne 0)")).to be > script.index("icacls.exe")
      expect(script).to include("Failed to restrict the secret directory ACLs.")
    end

    initialize_script = File.read(script_paths.fetch(0))
    role_password_script = File.read(script_paths.fetch(1))
    expect(initialize_script.scan("Assert-PostgresIdentifier").length).to be >= 3
    expect(role_password_script.scan("Assert-PostgresIdentifier").length).to be >= 4
    expect(initialize_script).to include("Notification key ID must contain 1-64")

    encryption_secret_names = %w[
      active_record_encryption_primary_key
      active_record_encryption_deterministic_key
      active_record_encryption_key_derivation_salt
    ]
    encryption_secret_names.each do |name|
      expect(initialize_script).to include("Write-NewSecret '#{name}'")
      expect(windows_compose.dig("secrets", name, "file")).to eq("${AF_#{name.upcase}_FILE:-./secrets/#{name}}")

      %w[migration backend authentication worker].each do |service_name|
        service = windows_compose.dig("services", service_name)
        expect(service.dig("environment", "#{name.upcase}_FILE")).to eq("/run/secrets/#{name}")
        expect(service.fetch("secrets")).to include(name)
      end
    end
    platform_root_secret_names = %w[
      platform_root_ingress_signing_key
      platform_root_pin_pepper
      platform_root_pin_reset_verifier_key
      platform_root_totp_recovery_verifier_key
    ]
    expect(windows_compose.dig("services", "backend", "environment", "PLATFORM_ROOT_AUTHENTICATION_ENABLED"))
      .to eq("true")
    platform_root_secret_names.each do |name|
      expect(initialize_script).to include("Write-NewSecret '#{name}'")
      expect(windows_compose.dig("secrets", name, "file")).to eq("${AF_#{name.upcase}_FILE:-./secrets/#{name}}")
      expect(windows_compose.dig("services", "backend", "environment", "#{name.upcase}_FILE"))
        .to eq("/run/secrets/#{name}")
      expect(windows_compose.dig("services", "backend", "secrets")).to include(name)

      %w[migration authentication worker].each do |service_name|
        expect(windows_compose.dig("services", service_name, "secrets")).not_to include(name)
      end
    end

    backup_script = repository_root.join("deploy/windows/scripts/backup.sh")
    expect(backup_script).to be_executable
    attributes = File.read(repository_root.join(".gitattributes"))
    expect(attributes).to include(
      "/deploy/windows/scripts/*.sh text eol=lf",
      "/deploy/windows/scripts/*.ps1 text eol=lf"
    )
  end

  it "binds restore credentials to the exact isolated database URL" do
    command = windows_compose.dig("services", "restore", "command").join("\n")
    password = "a" * 48
    exact = "postgresql://after_four_restore:#{password}@recovery_database:5432/" \
      "after_four_recovery?application_name=after_four_restore"

    expect(execute_restore_guard(command, exact)).to eq(0)
    expect(execute_restore_guard(command, exact.sub("after_four_recovery?", "after_four_recovery_other?")))
      .to eq(78)
    expect(execute_restore_guard(command, "#{exact}&sslmode=disable")).to eq(78)
    expect(execute_restore_guard(command, exact.sub("after_four_restore:", "other_user:"))).to eq(78)
  end
end
