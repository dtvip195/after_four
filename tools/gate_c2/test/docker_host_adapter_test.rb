# frozen_string_literal: true

require_relative "test_helper"

class DockerHostAdapterTest < Minitest::Test
  Result = AfterFour::GateC2::ProcessExecutor::Result
  Package = Data.define(
    :manifest, :candidate_sha256, :manifest_sha256, :repository_head,
    :runner_image_digest, :postgres_image_digest
  )

  class FakeDocker
    attr_reader :calls

    def initialize(image_valid: true, postgres_version: "18.7")
      @image_valid = image_valid
      @postgres_version = postgres_version
      @calls = []
      @containers = []
    end

    def names(_kind) = []

    def inspect_image(image)
      {
        "RepoDigests" => @image_valid ? [image] : [],
        "Os" => "linux",
        "Architecture" => "arm64",
        "Config" => {
          "User" => image.start_with?("runner") ? "10001:10001" : "",
          "Entrypoint" => image.start_with?("runner") ? ["/usr/local/bin/after-four-gate-c2-runner"] : ["docker-entrypoint.sh"]
        }
      }
    end

    def run(arguments, input: "", timeout_seconds: 60, allowed_statuses: [0])
      calls << { arguments: arguments, input: input, timeout_seconds: timeout_seconds, allowed_statuses: allowed_statuses }
      @containers << arguments.fetch(arguments.index("--name") + 1) if arguments.first(2) == ["container", "create"]
      stdout = if input.include?("SHOW server_version")
                 "#{@postgres_version}\n"
               elsif input.include?("FROM pg_roles")
                 "synthetic_migration:f:f\nsynthetic_runtime:f:f\n"
               elsif input.include?("pg_get_userbyid")
                 input.scan(/'(synthetic_[a-z0-9_]+)'/).flatten.sort.map { |name| "#{name}:synthetic_migration" }.join("\n") + "\n"
               elsif input.include?("SELECT count(*) FROM pg_database")
                 "0\n"
               elsif arguments.include?("/proc/net/route")
                 "Iface Destination Gateway Flags RefCnt Use Metric Mask\neth0 0000000A 00000000 0001 0 0 0 00FFFFFF\n"
               elsif arguments.join(" ").include?("/var/lib/postgresql") && arguments.include?("stat")
                 "999:999:700:/var/lib/postgresql/18/docker\n"
               elsif arguments.join(" ").include?("/after-four/work") && arguments.include?("stat")
                 "0:0:711:/after-four/work\n10001:10001:700:/after-four/work/home\n"
               else
                 ""
               end
      exit_status = arguments.join(" ").include?("CREATE DATABASE $2") ? 1 : 0
      exit_status = 1 if arguments.join(" ").include?("/dev/tcp")
      Result.new(argv: arguments, stdout: stdout, stderr: "", exit_status: exit_status)
    end

    def json(arguments)
      if arguments.first(2) == ["network", "inspect"]
        return [{
          "Internal" => true,
          "Labels" => { "after-four.gate-c2.execution" => "synthetic-gate-c2" },
          "Containers" => @containers.to_h { |name| [name, { "Name" => name }] }
        }]
      end
      if arguments.first(2) == ["container", "inspect"]
        name = arguments.last
        return [{
          "State" => { "ExitCode" => 0 },
          "Config" => { "User" => name.end_with?("runner") ? "10001:10001" : "" },
          "HostConfig" => {
            "PortBindings" => {}, "ReadonlyRootfs" => true, "Privileged" => false,
            "CapAdd" => [], "SecurityOpt" => ["no-new-privileges"]
          },
          "NetworkSettings" => { "Networks" => { "synthetic-gate-c2-network" => {} } },
          "Mounts" => [{ "Type" => "volume", "Destination" => "/synthetic" }]
        }]
      end
      raise "unexpected JSON call: #{arguments.inspect}"
    end
  end

  def package
    prefix = "synthetic-gate-c2"
    Package.new(
      manifest: {
        "platform" => "linux/arm64",
        "postgres_version" => "18.7",
        "resources" => {
          "prefix" => prefix,
          "network" => "#{prefix}-network",
          "postgres_container" => "#{prefix}-postgres",
          "runner_container" => "#{prefix}-runner",
          "postgres_data_volume" => "#{prefix}-postgres-data",
          "bootstrap_secret_volume" => "#{prefix}-bootstrap-secret",
          "runner_secret_volume" => "#{prefix}-runner-secret",
          "contract_volume" => "#{prefix}-contract",
          "work_volume" => "#{prefix}-work",
          "evidence_volume" => "#{prefix}-evidence"
        },
        "roles" => {
          "bootstrap" => "synthetic_bootstrap",
          "migration" => "synthetic_migration",
          "runtime" => "synthetic_runtime"
        },
        "databases" => {
          "migration" => "synthetic_migration_db",
          "spec_control" => "synthetic_spec_control",
          "structure" => "synthetic_structure",
          "pool" => (1..AfterFour::GateC2::ExecutionPackage::PROOF_POOL_SIZE).map do |number|
            format("synthetic_gate_c2_pool_%02d", number)
          end
        },
        "limits" => {
          "command_timeout_seconds" => 900,
          "execution_timeout_seconds" => 7200,
          "cpus" => 2,
          "memory_bytes" => 4_294_967_296,
          "pids" => 512
        },
        "evidence" => { "destination" => "/synthetic/evidence" }
      },
      candidate_sha256: SYNTHETIC_CANDIDATE_SHA,
      manifest_sha256: SYNTHETIC_MANIFEST_SHA,
      repository_head: "1" * 40,
      runner_image_digest: "runner@sha256:#{'a' * 64}",
      postgres_image_digest: "postgres@sha256:#{'b' * 64}"
    )
  end

  def contract_files
    AfterFour::GateC2::DockerHostAdapter::CONTRACT_FILES.to_h { |name| [name, "synthetic-#{name}\n"] }
  end

  def secrets
    {
      "bootstrap-password" => "Z" * 32,
      "migration-password" => "Y" * 32,
      "runtime-password" => "X" * 32
    }
  end

  def adapter(docker)
    AfterFour::GateC2::DockerHostAdapter.new(
      docker: docker,
      preflight_probe: Object.new,
      contract_files: contract_files,
      secrets: secrets
    )
  end

  def test_rejects_wrong_image_digest
    assert_gate_failure("IMAGE_DIGEST_MISMATCH") { adapter(FakeDocker.new(image_valid: false)).verify_images(package) }
  end

  def test_resource_creation_uses_internal_network_volumes_and_stdin_only_for_secrets
    docker = FakeDocker.new
    created = adapter(docker).create_resources(package)
    argv = docker.calls.flat_map { |call| call.fetch(:arguments) }

    assert_includes docker.calls.first.fetch(:arguments), "--internal"
    assert_equal 8, created.fetch("ledger").length
    secrets.each_value { |secret| refute_includes argv, secret }
    assert_equal 2, docker.calls.count { |call| secrets.value?(call.fetch(:input)) }
    assert docker.calls.any? { |call| call.fetch(:arguments).include?("--cap-add") && call.fetch(:arguments).include?("CHOWN") }
  end

  def test_bootstrap_creates_only_nocreatedb_task_roles_and_bound_inventory
    docker = FakeDocker.new
    value = adapter(docker)
    value.create_resources(package)
    result = value.bootstrap_databases(package)
    sql = docker.calls.map { |call| call.fetch(:input) }.find { |input| input.include?("CREATE ROLE") }
    inventory = docker.calls.map { |call| call.fetch(:input) }.find { |input| input.include?(SYNTHETIC_CANDIDATE_SHA) }

    assert_equal "PASS", result.fetch("status")
    assert_equal 2, sql.scan("NOCREATEDB").length
    refute_match(/\sCREATEDB\s/, sql)
    assert_includes inventory, SYNTHETIC_MANIFEST_SHA
    refute_includes inventory, secrets.fetch("bootstrap-password")
    inventory_stage = docker.calls.find { |call| call.fetch(:arguments).include?("database-pool.json") }
    assert_includes inventory_stage.fetch(:arguments), "10001:10001"
    assert_includes inventory_stage.fetch(:arguments), "0600"
  end

  def test_wrong_runtime_postgres_version_fails_closed
    docker = FakeDocker.new(postgres_version: "18.6")
    value = adapter(docker)
    value.create_resources(package)

    assert_gate_failure("POSTGRES_RUNTIME_VERSION_INVALID") { value.bootstrap_databases(package) }
  end

  def test_runner_network_evidence_contains_the_exact_two_members
    docker = FakeDocker.new
    value = adapter(docker)
    value.create_resources(package)
    value.run_runner(package)

    assert_equal(
      %w[synthetic-gate-c2-postgres synthetic-gate-c2-runner],
      value.condition_results.fetch("C06").fetch("evidence").fetch("network_members")
    )
  end
end
