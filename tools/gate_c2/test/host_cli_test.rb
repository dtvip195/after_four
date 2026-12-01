# frozen_string_literal: true

require_relative "test_helper"
load File.expand_path("../bin/after-four-gate-c2-host", __dir__)

class HostCLITest < Minitest::Test
  Package = Data.define(:manifest, :candidate_sha256, :manifest_sha256)

  def test_missing_contract_fails_before_any_docker_probe
    _stdout, stderr = capture_io do
      assert_equal 10, AfterFour::GateC2::HostCLI.call([
        "validate", "/synthetic/missing", "/synthetic/missing-state", "2026-12-01T00:00:00Z"
      ])
    end

    assert_includes stderr, "HOST_CONTRACT_DIRECTORY_INVALID"
  end

  def test_unknown_command_does_not_fall_back_to_execution
    _stdout, stderr = capture_io do
      assert_equal 64, AfterFour::GateC2::HostCLI.call(["proof", "/synthetic/missing"])
    end

    assert_includes stderr, "usage:"
  end

  def test_host_result_checksum_binds_cleanup_conditions_and_review_pending_status
    Dir.mktmpdir do |directory|
      destination = File.join(directory, "gate-evidence")
      package = Package.new(
        manifest: { "evidence" => { "destination" => destination } },
        candidate_sha256: "a" * 64,
        manifest_sha256: "b" * 64
      )
      result = AfterFour::GateC2::HostOrchestrator::Result.new(
        status: AfterFour::GateC2::HostOrchestrator::REVIEW_PENDING_STATUS,
        evidence: {
          "transfer" => { "manifest_sha256" => "c" * 64 },
          "cleanup_verification" => { "status" => "PASS", "residuals" => [] },
          "condition_verification" => { "status" => "PASS", "conditions" => {} }
        },
        failure_code: nil
      )

      identity = AfterFour::GateC2::HostCLI.write_host_result!(package, result)
      result_path = identity.fetch("host_result_path")
      checksum_path = identity.fetch("host_result_sha256_path")
      bytes = File.binread(result_path)
      parsed = JSON.parse(bytes)

      assert_equal "EVIDENCE_READY_FOR_INDEPENDENT_REVIEW", parsed.fetch("status")
      assert_equal "PASS", parsed.dig("evidence", "cleanup_verification", "status")
      assert_equal "PASS", parsed.dig("evidence", "condition_verification", "status")
      assert_equal Digest::SHA256.hexdigest(bytes), identity.fetch("host_result_sha256")
      assert_equal "#{identity.fetch('host_result_sha256')}\n", File.binread(checksum_path)
      assert_equal 0o400, File.stat(result_path).mode & 0o777
      assert_equal 0o444, File.stat(checksum_path).mode & 0o777
    end
  end

  def test_review_pending_is_successful_execution_but_not_final_pass
    stdout, = capture_io do
      assert_equal 0, AfterFour::GateC2::HostCLI.emit(
        "status" => AfterFour::GateC2::HostOrchestrator::REVIEW_PENDING_STATUS
      )
    end

    assert_includes stdout, "EVIDENCE_READY_FOR_INDEPENDENT_REVIEW"
    refute_includes stdout, '"status":"PASS"'
  end
end
