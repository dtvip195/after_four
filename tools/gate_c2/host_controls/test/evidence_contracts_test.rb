# frozen_string_literal: true

require_relative "test_helper"

class EvidenceContractsTest < Minitest::Test
  REQUEST_SHA = "a" * 64

  def request
    {
      "request_id" => "POS-2A-B2-SYNTHETIC",
      "source_commit" => "b" * 40,
      "source_manifest_sha256" => "c" * 64,
      "build_context_sha256" => "d" * 64,
      "approved_exceptions" => ["SYNTHETIC_EXCEPTION"]
    }
  end

  def test_prepares_pending_authorization_b_package_without_issuing_decision
    bytes = canonical_json(request)
    package = AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
      build_request_bytes: bytes,
      expected_build_request_sha256: Digest::SHA256.hexdigest(bytes)
    )

    assert_equal "PENDING_OWNER_COORDINATOR_DECISION", package.fetch("status")
    assert_equal "NOT_AUTHORIZED", package.fetch("authority")
    decision_bytes = package.fetch("proposed_decision_bytes")
    assert_equal Digest::SHA256.hexdigest(decision_bytes), package.fetch("proposed_decision_sha256")
    assert_equal "GATE_C2_SUCCESSOR_BUILD_AUTHORIZED", JSON.parse(decision_bytes).fetch("status")
    assert_equal "Authorization B does not authorize Gate C2 execution", package.fetch("scope_boundary")
  end

  def test_rejects_mismatched_build_request
    bytes = JSON.pretty_generate(request) + "\n"
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
        build_request_bytes: bytes,
        expected_build_request_sha256: "0" * 64
      )
    end
    assert_equal "BUILD_REQUEST_HASH_MISMATCH", error.code
  end

  def test_rejects_malformed_build_request_contract
    malformed = request.merge("approved_exceptions" => "not-an-array")
    bytes = canonical_json(malformed)
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
        build_request_bytes: bytes,
        expected_build_request_sha256: Digest::SHA256.hexdigest(bytes)
      )
    end
    assert_equal "BUILD_REQUEST_SCHEMA_INVALID", error.code
  end

  def test_image_scan_contract_keeps_candidate_pending_and_validates_exact_post_build_evidence
    pending = AfterFour::GateC2::HostControls::ImageScanContract.pending(
      platform: "linux/arm64", severity_threshold: "HIGH"
    )
    assert_equal "PENDING_SUCCESSOR_IMAGE", pending.fetch("status")

    evidence = pending.merge(
      "status" => "COMPLETE",
      "image_digest" => "runner@sha256:#{'1' * 64}",
      "scanner" => { "name" => "grype", "version" => "0.121.3", "binary_sha256" => "6" * 64 },
      "sbom_generator" => { "name" => "syft", "version" => "1.57.2", "binary_sha256" => "7" * 64 },
      "vulnerability_database" => { "identity" => "sha256:#{'2' * 64}", "updated_at" => "2026-11-30T00:00:00Z" },
      "scan_configuration_sha256" => "8" * 64,
      "raw_report_sha256" => "3" * 64,
      "sbom_sha256" => "4" * 64,
      "scan_started_at" => "2026-11-30T00:01:00Z",
      "scan_completed_at" => "2026-11-30T00:02:00Z",
      "findings" => {
        "critical" => 0, "high" => 0, "unfixed" => 0, "disputed" => 0,
        "application" => 0, "os" => 0, "runtime" => 0, "base_image" => 0
      },
      "suppressions" => []
    )
    assert AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(evidence)

    bad = evidence.merge("image_digest" => "runner@sha256:#{'5' * 64}")
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        bad, expected_image_digest: evidence.fetch("image_digest")
      )
    end
    assert_equal "IMAGE_SCAN_DIGEST_MISMATCH", error.code

    over_threshold = evidence.merge("findings" => evidence.fetch("findings").merge("high" => 1))
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(over_threshold)
    end
    assert_equal "IMAGE_SCAN_THRESHOLD_EXCEEDED", error.code

    missing_configuration = evidence.reject { |key, _value| key == "scan_configuration_sha256" }
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(missing_configuration)
    end
    assert_equal "IMAGE_SCAN_EVIDENCE_INVALID", error.code

    wrong_platform = evidence.merge("platform" => "linux/amd64")
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        wrong_platform, expected_platform: "linux/arm64"
      )
    end
    assert_equal "IMAGE_SCAN_PLATFORM_MISMATCH", error.code
  end
end
