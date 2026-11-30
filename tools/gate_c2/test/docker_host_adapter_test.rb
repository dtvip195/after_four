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

    def initialize(image_valid: true)
      @image_valid = image_valid
      @calls = []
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
      stdout = if input.include?("SHOW server_version")
                 "18.7\n"
               elsif input.include?("FROM pg_roles")
                 "synthetic_migration:f:f\nsynthetic_runtime:f:f\n"
               else
                 ""
               end
      Result.new(argv: arguments, stdout: stdout, stderr: "", exit_status: 0)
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
          "secret_volume" => "#{prefix}-secret",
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
          "pool" => %w[synthetic_pool_01 synthetic_pool_02]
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
    assert_equal 7, created.length
    secrets.each_value { |secret| refute_includes argv, secret }
    assert_equal 3, docker.calls.count { |call| secrets.value?(call.fetch(:input)) }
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
  end
end
