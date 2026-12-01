# frozen_string_literal: true

require_relative "test_helper"

class BuildToolchainIdentityTest < Minitest::Test
  Result = Data.define(:stdout, :stderr, :exit_status)

  class Docker
    def version
      {
        "Client" => { "Version" => "29.8.0", "GitCommit" => "client", "Os" => "darwin", "Arch" => "arm64" },
        "Server" => {
          "Platform" => { "Name" => "Docker Desktop 4.91.0" },
          "Version" => "29.8.0", "GitCommit" => "server", "Os" => "linux", "Arch" => "arm64"
        }
      }
    end
  end

  class Executor
    def run(argv, **)
      case argv
      when ["docker", "buildx", "version"]
        Result.new(stdout: "github.com/docker/buildx v0.37.0 abcdef\n", stderr: "", exit_status: 0)
      when ["docker", "buildx", "ls", "--format", "{{json .}}"]
        builder = {
          "Current" => true, "Driver" => "docker", "Dynamic" => false,
          "LastActivity" => "volatile",
          "Name" => "desktop-linux",
          "Nodes" => [{
            "Name" => "desktop-linux", "Endpoint" => "desktop-linux", "Status" => "running",
            "Version" => "v0.33.0", "IDs" => ["worker-one"],
            "Platforms" => ["linux/amd64", "linux/arm64"],
            "Labels" => { "worker.z" => "last", "worker.a" => "first" },
            "GCPolicy" => [{ "volatile" => true }]
          }]
        }
        Result.new(stdout: "#{JSON.generate(builder)}\n", stderr: "", exit_status: 0)
      else
        raise "unexpected argv: #{argv.inspect}"
      end
    end
  end

  class DuplicateCurrentExecutor < Executor
    def run(argv, **)
      result = super
      return result unless argv == ["docker", "buildx", "ls", "--format", "{{json .}}"]

      Result.new(stdout: result.stdout * 2, stderr: result.stderr, exit_status: result.exit_status)
    end
  end

  def test_captures_only_stable_exact_builder_identity_and_validates_canonical_bytes
    identity = AfterFour::GateC2::BuildToolchainIdentity.capture(
      docker: Docker.new, executor: Executor.new, captured_at: "2026-12-01T05:00:00Z"
    )

    assert_equal "after-four-gate-c2-build-toolchain-identity-v1", identity.fetch("schema_version")
    assert_equal "v0.33.0", identity.dig("builder", "buildkit_version")
    assert_equal %w[linux/amd64 linux/arm64], identity.dig("builder", "platforms")
    refute identity.fetch("builder").key?("last_activity")
    refute identity.fetch("builder").key?("gc_policy")
    bytes = JSON.generate(identity) + "\n"
    sha256 = Digest::SHA256.hexdigest(bytes)
    assert AfterFour::GateC2::BuildToolchainIdentity.validate!(bytes: bytes, expected_sha256: sha256)

    assert_gate_failure("BUILD_TOOLCHAIN_IDENTITY_HASH_MISMATCH") do
      AfterFour::GateC2::BuildToolchainIdentity.validate!(bytes: bytes, expected_sha256: "0" * 64)
    end
    assert_gate_failure("BUILD_TOOLCHAIN_IDENTITY_INVALID") do
      AfterFour::GateC2::BuildToolchainIdentity.validate!(bytes: JSON.pretty_generate(identity) + "\n", expected_sha256: Digest::SHA256.hexdigest(JSON.pretty_generate(identity) + "\n"))
    end
  end

  def test_capture_tolerates_duplicate_identical_current_builder_rows_from_buildx
    identity = AfterFour::GateC2::BuildToolchainIdentity.capture(
      docker: Docker.new, executor: DuplicateCurrentExecutor.new, captured_at: "2026-12-01T05:00:00Z"
    )

    assert_equal "desktop-linux", identity.dig("builder", "name")
    assert_equal ["worker-one"], identity.dig("builder", "worker_ids")
  end
end
