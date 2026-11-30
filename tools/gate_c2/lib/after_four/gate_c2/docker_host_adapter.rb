# frozen_string_literal: true

module AfterFour
  module GateC2
    class DockerHostAdapter
      CONTRACT_FILES = %w[
        candidate.json candidate.sha256 execution-manifest.json execution-manifest.sha256
        owner-decision.json owner-decision.sha256
      ].freeze
      SECRET_FILES = %w[bootstrap-password migration-password runtime-password].freeze
      SECRET = /\A[A-Za-z0-9_-]{32,128}\z/

      attr_reader :created_resources

      def initialize(
        docker:, preflight_probe:, contract_files:, secrets:, clock: Time,
        command_contract: DockerCommandContract.new, transfer: EvidenceTransfer.new,
        cleanup_verifier: CleanupVerifier.new
      )
        @docker = docker
        @preflight_probe = preflight_probe
        @contract_files = contract_files
        @secrets = secrets
        @clock = clock
        @command_contract = command_contract
        @transfer = transfer
        @cleanup_verifier = cleanup_verifier
        @created_resources = []
        @preexisting_resources = []
        validate_inputs!
      end

      def preflight(package)
        evidence = @preflight_probe.capture(package)
        PreflightValidator.new(package: package).validate!(evidence)
        evidence
      end

      def verify_images(package)
        runner = verify_image!(package.runner_image_digest, package.manifest.fetch("platform"))
        verify_image!(package.postgres_image_digest, package.manifest.fetch("platform"))
        reject!("RUNNER_IMAGE_USER_INVALID") unless runner.dig("Config", "User") == "10001:10001"
        reject!("RUNNER_IMAGE_ENTRYPOINT_INVALID") unless runner.dig("Config", "Entrypoint") == ["/usr/local/bin/after-four-gate-c2-runner"]
        {
          "status" => "PASS",
          "runner_image_digest" => package.runner_image_digest,
          "postgres_image_digest" => package.postgres_image_digest,
          "platform" => package.manifest.fetch("platform")
        }
      end

      def create_resources(package)
        @package = package
        resources = package.manifest.fetch("resources")
        capture_preexisting!
        create_network(resources.fetch("network"))
        %w[postgres_data_volume secret_volume contract_volume work_volume evidence_volume].each do |key|
          create_volume(resources.fetch(key))
        end
        stage_inputs!
        create_container(resources.fetch("postgres_container"), @command_contract.postgres_create(package))
        created_resources.map(&:dup)
      end

      def bootstrap_databases(package)
        postgres = package.manifest.fetch("resources").fetch("postgres_container")
        @docker.run(["container", "start", postgres])
        wait_for_postgres!(postgres, package.manifest.fetch("roles").fetch("bootstrap"))
        create_roles_and_databases!(package, postgres)
        write_database_inventory!(package, postgres)
        version = postgres_query(postgres, "SHOW server_version;").strip
        reject!("POSTGRES_RUNTIME_VERSION_INVALID") unless version == package.manifest.fetch("postgres_version")
        role_rows = postgres_query(
          postgres,
          "SELECT rolname || ':' || rolsuper || ':' || rolcreatedb FROM pg_roles " \
          "WHERE rolname IN ('#{package.manifest.dig('roles', 'migration')}', '#{package.manifest.dig('roles', 'runtime')}') ORDER BY rolname;"
        ).lines(chomp: true)
        reject!("DATABASE_ROLE_PRIVILEGE_INVALID") unless role_rows.length == 2 && role_rows.all? { |row| row.end_with?(":f:f") }
        {
          "status" => "PASS",
          "postgres_version" => version,
          "roles" => role_rows,
          "database_count" => all_databases(package).length,
          "inventory_expires_at" => @inventory_expires_at
        }
      end

      def run_runner(package)
        resources = package.manifest.fetch("resources")
        name = resources.fetch("runner_container")
        create_container(name, @command_contract.runner_create(package))
        @docker.run(
          ["container", "start", "--attach", name],
          timeout_seconds: package.manifest.fetch("limits").fetch("execution_timeout_seconds"),
          allowed_statuses: (0..255).to_a
        )
        inspection = inspect_container(name)
        exit_code = inspection.dig("State", "ExitCode")
        reject!("RUNNER_EXECUTION_FAILED") unless exit_code == 0
        { "status" => "PASS", "container" => name, "exit_code" => exit_code }
      end

      def transfer_evidence(package)
        resources = package.manifest.fetch("resources")
        helper = "#{resources.fetch('prefix')}-evidence-export"
        create_container(helper, [
          "container", "create", "--name", helper, "--network", "none", "--read-only",
          "--cap-drop", "ALL", "--security-opt", "no-new-privileges", "--pids-limit", "64",
          "--cpus", "1", "--memory", "134217728",
          "--mount", "type=volume,source=#{resources.fetch('evidence_volume')},target=/source,readonly",
          package.postgres_image_digest, "true"
        ])
        Dir.mktmpdir("after-four-gate-c2-transfer-") do |directory|
          source = Pathname(directory).join("finalized")
          @docker.run(["container", "cp", "#{helper}:/source/finalized", source.to_s])
          manifest_sha256 = Digest::SHA256.file(source.join("MANIFEST.sha256")).hexdigest
          @transfer.transfer_and_verify!(
            source: source,
            destination: package.manifest.dig("evidence", "destination"),
            expected_manifest_sha256: manifest_sha256,
            execution_id: execution_id(package)
          )
        end
      end

      def cleanup(_resources)
        results = created_resources.reverse.map do |resource|
          cleanup_resource(resource)
        end
        {
          "status" => results.all? { |entry| entry.fetch("status") == "REMOVED" } ? "PASS" : "FAIL",
          "resources" => results
        }
      end

      def verify_cleanup(_resources)
        post_cleanup = []
        post_cleanup = resource_inventory
        @cleanup_verifier.verify!(
          execution_id: execution_id(@package),
          created_resources: created_resources,
          cleanup_results: cleanup_results,
          preexisting_resources: @preexisting_resources,
          post_cleanup_resources: post_cleanup
        )
      rescue Failure => error
        { "status" => "FAIL", "code" => error.code, "residuals" => created_names & post_cleanup.to_a }
      end

      private

      def validate_inputs!
        reject!("HOST_CONTRACT_FILES_INVALID") unless @contract_files.is_a?(Hash) && @contract_files.keys.sort == CONTRACT_FILES.sort
        reject!("HOST_SECRET_SET_INVALID") unless @secrets.is_a?(Hash) && @secrets.keys.sort == SECRET_FILES.sort
        reject!("HOST_SECRET_INVALID") unless @secrets.values.all? { |value| value.is_a?(String) && value.match?(SECRET) }
      end

      def verify_image!(digest, platform)
        inspection = @docker.inspect_image(digest)
        reject!("IMAGE_DIGEST_MISMATCH") unless inspection.fetch("RepoDigests", []).include?(digest)
        os, architecture = platform.split("/", 2)
        reject!("IMAGE_PLATFORM_MISMATCH") unless inspection.fetch("Os") == os && inspection.fetch("Architecture") == architecture
        inspection
      end

      def capture_preexisting!
        @preexisting_resources = resource_inventory
        conflicts = expected_resource_names & @preexisting_resources
        reject!("HOST_RESOURCE_CONFLICT") unless conflicts.empty?
      end

      def resource_inventory
        %w[container network volume].flat_map { |kind| @docker.names(kind) }.sort
      end

      def expected_resource_names
        @package.manifest.fetch("resources").except("prefix").values.sort
      end

      def create_network(name)
        @docker.run([
          "network", "create", "--internal",
          "--label", "after-four.gate-c2.execution=#{execution_id(@package)}", name
        ])
        record_resource("network", name)
      end

      def create_volume(name)
        @docker.run([
          "volume", "create", "--label", "after-four.gate-c2.execution=#{execution_id(@package)}", name
        ])
        record_resource("volume", name)
      end

      def create_container(name, command)
        @docker.run(command)
        record_resource("container", name)
      end

      def record_resource(kind, name)
        @created_resources << { "kind" => kind, "name" => name, "execution_id" => execution_id(@package) }
      end

      def stage_inputs!
        resources = @package.manifest.fetch("resources")
        @contract_files.each do |name, bytes|
          stage_file(resources.fetch("contract_volume"), name, bytes, "0444", "10001:10001")
        end
        @secrets.each do |name, bytes|
          stage_file(resources.fetch("secret_volume"), name, bytes, "0400", "10001:10001")
        end
      end

      def stage_file(volume, name, bytes, mode, owner)
        reject!("HOST_STAGE_FILE_INVALID") unless (CONTRACT_FILES + SECRET_FILES).include?(name)
        script = "set -eu; umask 077; cat > /payload/$1; chown $2 /payload/$1; chmod $3 /payload/$1"
        @docker.run([
          "run", "--rm", "--network", "none", "--read-only", "--cap-drop", "ALL",
          "--cap-add", "CHOWN", "--cap-add", "DAC_OVERRIDE", "--security-opt", "no-new-privileges",
          "--pids-limit", "64", "--cpus", "1", "--memory", "134217728",
          "--mount", "type=volume,source=#{volume},target=/payload", "--entrypoint", "/bin/sh",
          @package.postgres_image_digest, "-ceu", script, "stage", name, owner, mode
        ], input: bytes)
      end

      def wait_for_postgres!(container, role)
        60.times do
          result = @docker.run(
            ["container", "exec", container, "pg_isready", "--username", role, "--dbname", "postgres"],
            allowed_statuses: [0, 1, 2]
          )
          return if result.exit_status.zero?

          sleep 1
        end
        reject!("POSTGRES_READINESS_TIMEOUT")
      end

      def create_roles_and_databases!(package, container)
        roles = package.manifest.fetch("roles")
        sql = [
          role_sql(roles.fetch("migration"), @secrets.fetch("migration-password")),
          role_sql(roles.fetch("runtime"), @secrets.fetch("runtime-password")),
          *all_databases(package).map { |database| "CREATE DATABASE #{database} OWNER #{roles.fetch('migration')};" }
        ].join("\n") + "\n"
        postgres_psql(container, sql)
      end

      def role_sql(role, password)
        "CREATE ROLE #{role} LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT PASSWORD '#{password}';"
      end

      def all_databases(package)
        databases = package.manifest.fetch("databases")
        databases.values_at("migration", "spec_control", "structure") + databases.fetch("pool")
      end

      def write_database_inventory!(package, container)
        @inventory_expires_at = (@clock.now.utc + package.manifest.dig("limits", "execution_timeout_seconds")).iso8601
        inventory = DatabaseInventory.new(
          candidate_sha256: package.candidate_sha256,
          manifest_sha256: package.manifest_sha256,
          execution_id: execution_id(package),
          databases: package.manifest.dig("databases", "pool"),
          expires_at: @inventory_expires_at,
          clock: @clock
        )
        @docker.run([
          "container", "exec", "--interactive", container, "/bin/sh", "-ceu",
          "umask 077; cat > /after-four/work/database-pool.json; chmod 0600 /after-four/work/database-pool.json"
        ], input: JSON.generate(inventory.evidence) + "\n")
      end

      def postgres_query(container, sql)
        postgres_psql(container, sql, tuples_only: true).stdout
      end

      def postgres_psql(container, sql, tuples_only: false)
        role = @package.manifest.dig("roles", "bootstrap")
        command = [
          "container", "exec", "--interactive", container, "/bin/sh", "-ceu",
          "PGPASSWORD=\"$(cat /run/secrets/after-four-gate-c2/bootstrap-password)\" exec psql \"$@\"",
          "psql", "--no-psqlrc", "--set", "ON_ERROR_STOP=1", "--username", role, "--dbname", "postgres"
        ]
        command.concat(["--tuples-only", "--no-align"]) if tuples_only
        @docker.run(command, input: sql)
      end

      def inspect_container(name)
        values = @docker.json(["container", "inspect", name])
        reject!("CONTAINER_INSPECT_INVALID") unless values.is_a?(Array) && values.one?
        values.first
      end

      def cleanup_resource(resource)
        arguments = case resource.fetch("kind")
                    when "container" then ["container", "rm", "--force", resource.fetch("name")]
                    when "volume" then ["volume", "rm", "--force", resource.fetch("name")]
                    when "network" then ["network", "rm", resource.fetch("name")]
                    else return resource.merge("status" => "FAILED")
                    end
        @docker.run(arguments)
        resource.merge("status" => "REMOVED")
      rescue Failure
        resource.merge("status" => "FAILED")
      end

      def cleanup_results
        inventory = resource_inventory
        created_resources.map do |resource|
          resource.merge("status" => (inventory.include?(resource.fetch("name")) ? "FAILED" : "REMOVED"))
        end
      end

      def created_names
        created_resources.map { |resource| resource.fetch("name") }
      end

      def execution_id(package)
        package.manifest.dig("resources", "prefix")
      end

      def reject!(code)
        raise Failure.new(code, "Gate C2 Docker host adapter rejected", 30)
      end
    end
  end
end
