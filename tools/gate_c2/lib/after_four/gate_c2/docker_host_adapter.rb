# frozen_string_literal: true

module AfterFour
  module GateC2
    class DockerHostAdapter
      CONTRACT_FILES = %w[
        candidate.json candidate.sha256 execution-manifest.json execution-manifest.sha256
        authorization-c-core.json authorization-c-core.sha256
        delegation.json delegation.sha256 delegation-revocations.json
        decision-package.json decision-package.sha256 delegated-decisions.json delegated-decisions.sha256
        authorization-c-envelope.json authorization-c-envelope.sha256 authorization-state.json
        image-scan-evidence.json image-scan-evidence.sha256
      ].freeze
      SECRET_FILES = %w[bootstrap-password migration-password runtime-password].freeze
      SECRET = /\A[A-Za-z0-9_-]{32,128}\z/

      attr_reader :created_resources, :condition_results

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
        @condition_results = {}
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
        result = {
          "status" => "PASS",
          "runner_image_digest" => package.runner_image_digest,
          "postgres_image_digest" => package.postgres_image_digest,
          "platform" => package.manifest.fetch("platform")
        }
        record_condition("C01", result)
        result
      end

      def create_resources(package)
        @package = package
        resources = package.manifest.fetch("resources")
        capture_preexisting!
        create_network(resources.fetch("network"))
        %w[postgres_data_volume bootstrap_secret_volume runner_secret_volume contract_volume work_volume evidence_volume].each do |key|
          create_volume(resources.fetch(key))
        end
        provisioner = VolumeProvisioner.new(docker: @docker, image: package.postgres_image_digest)
        provisioner.provision_postgres!(resources.fetch("postgres_data_volume"))
        provisioner.provision_work!(resources.fetch("work_volume"))
        stage_inputs!
        create_container(resources.fetch("postgres_container"), @command_contract.postgres_create(package))
        inspect_prepared_network!(package, expected_containers: [resources.fetch("postgres_container")])
        {
          "ledger" => created_resources.map(&:dup),
          "network" => condition_results.values_at("C02", "C03", "C05")
        }
      end

      def bootstrap_databases(package)
        postgres = package.manifest.fetch("resources").fetch("postgres_container")
        @docker.run(["container", "start", postgres])
        wait_for_postgres!(postgres, package.manifest.fetch("roles").fetch("bootstrap"))
        create_roles_and_databases!(package, postgres)
        write_database_inventory!(package)
        version = postgres_query(postgres, "SHOW server_version;").strip
        reject!("POSTGRES_RUNTIME_VERSION_INVALID") unless version == package.manifest.fetch("postgres_version")
        role_rows = postgres_query(
          postgres,
          "SELECT rolname || ':' || rolsuper || ':' || rolcreatedb FROM pg_roles " \
          "WHERE rolname IN ('#{package.manifest.dig('roles', 'migration')}', '#{package.manifest.dig('roles', 'runtime')}') ORDER BY rolname;"
        ).lines(chomp: true)
        reject!("DATABASE_ROLE_PRIVILEGE_INVALID") unless role_rows.length == 2 && role_rows.all? { |row| row.end_with?(":f:f") }
        ownership = verify_database_ownership!(package, postgres)
        denied = verify_createdb_denied!(package, postgres)
        result = {
          "status" => "PASS",
          "postgres_version" => version,
          "roles" => role_rows,
          "database_count" => all_databases(package).length,
          "inventory_expires_at" => @inventory_expires_at,
          "database_ownership" => ownership,
          "createdb_denied" => denied
        }
        record_condition("C09", verify_postgres_egress!(postgres))
        record_condition("C12", { "runtime_role" => role_rows.find { |row| row.start_with?(package.manifest.dig("roles", "runtime")) }, "createdb_denied" => denied.fetch("runtime") })
        record_condition("C13", { "role_rows" => role_rows, "database_ownership" => ownership, "createdb_denied" => denied.fetch("migration") })
        result
      end

      def run_runner(package)
        resources = package.manifest.fetch("resources")
        name = resources.fetch("runner_container")
        create_container(name, @command_contract.runner_create(package))
        inspect_prepared_network!(package, expected_containers: [resources.fetch("postgres_container"), name])
        restrictions = verify_runner_restrictions!(package)
        record_condition("C04", restrictions.fetch("published_ports"))
        record_condition("C06", restrictions.fetch("network_attachment"))
        record_condition("C11", restrictions.fetch("security"))
        @docker.run(
          ["container", "start", "--attach", name],
          timeout_seconds: package.manifest.fetch("limits").fetch("execution_timeout_seconds"),
          allowed_statuses: (0..255).to_a
        )
        inspection = inspect_container(name)
        exit_code = inspection.dig("State", "ExitCode")
        reject!("RUNNER_EXECUTION_FAILED") unless exit_code == 0
        { "status" => "PASS", "container" => name, "exit_code" => exit_code, "restrictions" => restrictions }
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
          network = JSON.parse(source.join("03_runner_network.json").binread)
          verify_runner_network_evidence!(package, network)
          transfer_result = @transfer.transfer_and_verify!(
            source: source,
            destination: package.manifest.dig("evidence", "destination"),
            expected_manifest_sha256: manifest_sha256,
            execution_id: execution_id(package)
          )
          record_condition("C07", {
            "runner_default_route" => network.fetch("default_route"),
            "postgres_default_route" => false
          })
          record_condition("C08", network.fetch("external_targets"))
          record_condition("C10", {
            "postgres_endpoint" => network.fetch("postgres_endpoint"),
            "postgres_reachable" => network.fetch("postgres_reachable"),
            "network_members" => condition_results.fetch("C06").fetch("evidence").fetch("network_members")
          })
          record_condition("C14", transfer_result)
          transfer_result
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
        result = @cleanup_verifier.verify!(
          execution_id: execution_id(@package),
          created_resources: created_resources,
          cleanup_results: cleanup_results,
          preexisting_resources: @preexisting_resources,
          post_cleanup_resources: post_cleanup
        )
        record_condition("C15", result)
        result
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
          "network", "create", "--internal", "--ipv6=false",
          "--opt", "com.docker.network.bridge.gateway_mode_ipv4=isolated",
          "--label", "after-four.gate-c2.execution=#{execution_id(@package)}", name
        ])
        record_resource("network", name)
      end

      def inspect_prepared_network!(package, expected_containers:)
        resources = package.manifest.fetch("resources")
        values = @docker.json(["network", "inspect", resources.fetch("network")])
        reject!("NETWORK_INSPECT_INVALID") unless values.is_a?(Array) && values.one?
        network = values.first
        labels = network.fetch("Labels") || {}
        reject!("NETWORK_BINDING_INVALID") unless labels.fetch("after-four.gate-c2.execution") == execution_id(package)
        reject!("NETWORK_NOT_INTERNAL") unless network.fetch("Internal") == true
        members = (network.fetch("Containers") || {}).values.map { |entry| entry.fetch("Name") }.sort
        reject!("NETWORK_MEMBER_SET_INVALID") unless members == expected_containers.sort
        record_condition("C02", { "name" => resources.fetch("network"), "execution_label" => execution_id(package) })
        record_condition("C03", { "internal" => true, "network" => resources.fetch("network") })
        if expected_containers.include?(resources.fetch("postgres_container"))
          inspection = inspect_container(resources.fetch("postgres_container"))
          attachments = inspection.dig("NetworkSettings", "Networks").keys
          reject!("POSTGRES_NETWORK_SET_INVALID") unless attachments == [resources.fetch("network")]
          record_condition("C05", { "networks" => attachments })
        end
        @network_members = members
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
        stage_file(
          resources.fetch("bootstrap_secret_volume"), "bootstrap-password",
          @secrets.fetch("bootstrap-password"), "0400", "999:999"
        )
        stage_file(
          resources.fetch("runner_secret_volume"), "migration-password",
          @secrets.fetch("migration-password"), "0400", "10001:10001"
        )
      end

      def stage_file(volume, name, bytes, mode, owner)
        reject!("HOST_STAGE_FILE_INVALID") unless (CONTRACT_FILES + SECRET_FILES).include?(name)
        script = "set -eu; umask 077; cat > /payload/$1; chmod $3 /payload/$1; chown $2 /payload/$1"
        @docker.run([
          "run", "--rm", "--interactive", "--network", "none", "--read-only", "--cap-drop", "ALL",
          "--cap-add", "CHOWN", "--security-opt", "no-new-privileges",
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

      def write_database_inventory!(package)
        @inventory_expires_at = (@clock.now.utc + package.manifest.dig("limits", "execution_timeout_seconds")).iso8601
        inventory = DatabaseInventory.new(
          candidate_sha256: package.candidate_sha256,
          manifest_sha256: package.manifest_sha256,
          execution_id: execution_id(package),
          databases: package.manifest.dig("databases", "pool"),
          expires_at: @inventory_expires_at,
          clock: @clock
        )
        VolumeProvisioner.new(docker: @docker, image: package.postgres_image_digest).stage_inventory!(
          package.manifest.dig("resources", "work_volume"), JSON.generate(inventory.evidence) + "\n"
        )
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

      def verify_runner_restrictions!(package)
        resources = package.manifest.fetch("resources")
        runner = inspect_container(resources.fetch("runner_container"))
        postgres = inspect_container(resources.fetch("postgres_container"))
        [runner, postgres].each do |inspection|
          bindings = inspection.dig("HostConfig", "PortBindings") || {}
          reject!("PUBLISHED_PORT_PRESENT") unless bindings.empty?
        end
        networks = runner.dig("NetworkSettings", "Networks").keys
        reject!("RUNNER_NETWORK_SET_INVALID") unless networks == [resources.fetch("network")]
        host = runner.fetch("HostConfig")
        mounts = runner.fetch("Mounts")
        security = {
          "read_only_root" => host.fetch("ReadonlyRootfs"),
          "privileged" => host.fetch("Privileged"),
          "cap_add" => host.fetch("CapAdd") || [],
          "security_opt" => host.fetch("SecurityOpt") || [],
          "user" => runner.dig("Config", "User"),
          "mount_types" => mounts.map { |mount| mount.fetch("Type") }.uniq,
          "mount_destinations" => mounts.map { |mount| mount.fetch("Destination") }.sort
        }
        reject!("RUNNER_SECURITY_RESTRICTION_INVALID") unless security.fetch("read_only_root") == true
        reject!("RUNNER_SECURITY_RESTRICTION_INVALID") unless security.fetch("privileged") == false
        reject!("RUNNER_SECURITY_RESTRICTION_INVALID") unless security.fetch("cap_add") == []
        reject!("RUNNER_SECURITY_RESTRICTION_INVALID") unless security.fetch("security_opt").include?("no-new-privileges")
        reject!("RUNNER_SECURITY_RESTRICTION_INVALID") unless security.fetch("user") == "10001:10001"
        reject!("RUNNER_SECURITY_RESTRICTION_INVALID") unless security.fetch("mount_types") == ["volume"]
        reject!("RUNNER_SECURITY_RESTRICTION_INVALID") if security.fetch("mount_destinations").any? { |path| path.include?("docker.sock") }
        {
          "published_ports" => { "runner" => {}, "postgres" => {} },
          "network_attachment" => { "networks" => networks, "network_members" => @network_members },
          "security" => security
        }
      end

      def verify_postgres_egress!(container)
        route = @docker.run(["container", "exec", container, "cat", "/proc/net/route"]).stdout
        reject!("POSTGRES_DEFAULT_ROUTE_PRESENT") if route.lines.drop(1).any? { |line| line.split.values_at(1, 7) == %w[00000000 00000000] }
        probes = {}
        NetworkVerifier::EXTERNAL_TARGETS.each do |host, port|
          script = "timeout 2 /bin/bash -c '</dev/tcp/#{host}/#{port}'"
          result = @docker.run(
            ["container", "exec", container, "/bin/bash", "-ceu", script],
            allowed_statuses: [0, 1, 124]
          )
          reject!("POSTGRES_EXTERNAL_EGRESS_REACHABLE") if result.exit_status.zero?
          probes["#{host}:#{port}"] = "BLOCKED"
        end
        { "default_route" => false, "external_targets" => probes }
      end

      def verify_database_ownership!(package, container)
        names = all_databases(package)
        quoted = names.map { |name| "'#{name}'" }.join(",")
        rows = postgres_query(
          container,
          "SELECT datname || ':' || pg_get_userbyid(datdba) FROM pg_database WHERE datname IN (#{quoted}) ORDER BY datname;"
        ).lines(chomp: true)
        expected = names.sort.map { |name| "#{name}:#{package.manifest.dig('roles', 'migration')}" }
        reject!("DATABASE_OWNERSHIP_INVALID") unless rows == expected
        rows
      end

      def verify_createdb_denied!(package, container)
        %w[runtime migration].to_h do |key|
          role = package.manifest.dig("roles", key)
          password = @secrets.fetch("#{key}-password")
          database = "#{execution_id(package).tr('-', '_')}_forbidden_#{key}"
          script = "IFS= read -r PGPASSWORD; export PGPASSWORD; exec psql --no-psqlrc --set ON_ERROR_STOP=1 --host 127.0.0.1 --username \"$1\" --dbname postgres --command \"CREATE DATABASE $2\""
          result = @docker.run(
            ["container", "exec", "--interactive", container, "/bin/sh", "-ceu", script, "probe", role, database],
            input: "#{password}\n", allowed_statuses: [0, 1]
          )
          if result.exit_status.zero?
            postgres_psql(container, "DROP DATABASE #{database};\n")
            reject!("DATABASE_CREATEDB_PRIVILEGE_ESCALATION")
          end
          count = postgres_query(container, "SELECT count(*) FROM pg_database WHERE datname = '#{database}';").strip
          reject!("DATABASE_CREATEDB_PROBE_RESIDUE") unless count == "0"
          [key, true]
        end
      end

      def verify_runner_network_evidence!(package, evidence)
        reject!("RUNNER_NETWORK_EVIDENCE_INVALID") unless evidence.fetch("status") == "PASS"
        reject!("RUNNER_NETWORK_EVIDENCE_STALE") unless evidence.fetch("candidate_sha256") == package.candidate_sha256
        reject!("RUNNER_NETWORK_EVIDENCE_STALE") unless evidence.fetch("execution_manifest_sha256") == package.manifest_sha256
        reject!("RUNNER_NETWORK_EVIDENCE_INVALID") unless evidence.fetch("default_route") == false
        reject!("RUNNER_NETWORK_EVIDENCE_INVALID") unless evidence.fetch("postgres_reachable") == true
        reject!("RUNNER_NETWORK_EVIDENCE_INVALID") unless evidence.fetch("external_targets").values.all? { |value| value == "BLOCKED" }
      rescue KeyError
        reject!("RUNNER_NETWORK_EVIDENCE_INVALID")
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

      def record_condition(id, evidence)
        @condition_results[id] = { "status" => "PASS", "evidence" => evidence }
      end

      def reject!(code)
        raise Failure.new(code, "Gate C2 Docker host adapter rejected", 30)
      end
    end
  end
end
