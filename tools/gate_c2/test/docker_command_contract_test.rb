# frozen_string_literal: true

require_relative "test_helper"

class DockerCommandContractTest < Minitest::Test
  Package = Data.define(:manifest, :runner_image_digest, :postgres_image_digest)

  def package
    resources = {
      "postgres_container" => "synthetic-postgres",
      "runner_container" => "synthetic-runner",
      "network" => "synthetic-network",
      "postgres_data_volume" => "synthetic-data",
      "bootstrap_secret_volume" => "synthetic-bootstrap-secret",
      "runner_secret_volume" => "synthetic-runner-secret",
      "contract_volume" => "synthetic-contract",
      "work_volume" => "synthetic-work",
      "evidence_volume" => "synthetic-evidence"
    }
    Package.new(
      manifest: {
        "resources" => resources,
        "roles" => { "bootstrap" => "synthetic_bootstrap" },
        "limits" => { "cpus" => 2, "memory_bytes" => 4_294_967_296, "pids" => 512 }
      },
      runner_image_digest: "synthetic-runner@sha256:#{'a' * 64}",
      postgres_image_digest: "postgres@sha256:#{'b' * 64}"
    )
  end

  def test_runner_is_bounded_and_has_no_host_or_docker_socket_mount
    command = AfterFour::GateC2::DockerCommandContract.new.runner_create(package)
    joined = command.join(" ")

    assert_includes command, "--read-only"
    assert_includes joined, "--cap-drop ALL"
    assert_includes joined, "no-new-privileges"
    assert_includes joined, "--user 10001:10001"
    refute_includes joined, "type=bind"
    refute_includes joined, "docker.sock"
    assert_includes joined, "synthetic-runner-secret"
    refute_includes joined, "synthetic-bootstrap-secret"
    assert_equal ["synthetic-runner@sha256:#{'a' * 64}", "run-proof"], command.last(2)
  end

  def test_postgres_uses_internal_network_and_secret_file_without_plaintext_password
    command = AfterFour::GateC2::DockerCommandContract.new.postgres_create(package)
    joined = command.join(" ")

    assert_includes joined, "--network synthetic-network"
    assert_includes joined, "POSTGRES_PASSWORD_FILE=/run/secrets/after-four-gate-c2/bootstrap-password"
    assert_includes joined, "synthetic-bootstrap-secret"
    refute_includes joined, "synthetic-runner-secret"
    refute_includes joined, "POSTGRES_PASSWORD="
    refute_includes joined, "CREATEDB"
    refute_includes joined, "--publish"
    assert_includes joined, "--user 999:999"
    assert_includes joined, "PGDATA=/var/lib/postgresql/18/docker"
  end
end
