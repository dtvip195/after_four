# frozen_string_literal: true

require_relative "test_helper"

class PreflightValidatorTest < Minitest::Test
  PackageIdentity = Data.define(:candidate_sha256, :manifest_sha256, :repository_head, :runner_image_digest, :postgres_image_digest, :manifest)

  def package
    PackageIdentity.new(
      candidate_sha256: SYNTHETIC_CANDIDATE_SHA,
      manifest_sha256: SYNTHETIC_MANIFEST_SHA,
      repository_head: "1" * 40,
      runner_image_digest: "runner@sha256:#{'2' * 64}",
      postgres_image_digest: AfterFour::GateC2::ExecutionPackage::POSTGRES_IMAGE,
      manifest: {
        "platform" => "linux/arm64",
        "evidence" => { "destination" => "/synthetic/evidence" },
        "limits" => { "cpus" => 2, "memory_bytes" => 4_294_967_296 }
      }
    )
  end

  def preflight
    {
      "schema_version" => "after-four-gate-c2-host-preflight-v1",
      "status" => "PASS",
      "captured_at" => "2026-11-30T12:00:00+09:00",
      "os" => "darwin",
      "architecture" => "arm64",
      "docker_version" => "29.8.0",
      "docker_daemon_id" => "synthetic-daemon",
      "runner_image_digest" => package.runner_image_digest,
      "postgres_image_digest" => package.postgres_image_digest,
      "postgres_version" => "18.7",
      "available_cpus" => 4,
      "available_memory_bytes" => 8_589_934_592,
      "available_disk_bytes" => 10_737_418_240,
      "workspace_clean" => true,
      "repository_head" => package.repository_head,
      "candidate_sha256" => package.candidate_sha256,
      "execution_manifest_sha256" => package.manifest_sha256,
      "tool_versions" => { "ruby" => "3.4.13", "docker" => "29.8.0", "git" => "2.52.0" },
      "evidence_destination" => "/synthetic/evidence",
      "clock_utc" => "2026-11-30T03:00:00Z",
      "filesystem_permissions" => true,
      "cleanup_capability" => true,
      "conflicts" => []
    }
  end

  def test_accepts_a_complete_exactly_bound_preflight
    assert AfterFour::GateC2::PreflightValidator.new(package: package).validate!(preflight)
  end

  def test_rejects_wrong_identity_dirty_workspace_conflicts_and_unknown_fields
    {
      "PREFLIGHT_CANDIDATE_STALE" => { "candidate_sha256" => "3" * 64 },
      "PREFLIGHT_WORKSPACE_DIRTY" => { "workspace_clean" => false },
      "PREFLIGHT_RESOURCE_CONFLICT" => { "conflicts" => [ "synthetic-network" ] },
      "PREFLIGHT_KEYS_INVALID" => { "unexpected" => true }
    }.each do |code, change|
      assert_gate_failure(code) do
        AfterFour::GateC2::PreflightValidator.new(package: package).validate!(preflight.merge(change))
      end
    end
  end
end
