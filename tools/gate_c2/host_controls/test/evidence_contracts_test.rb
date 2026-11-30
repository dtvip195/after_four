# frozen_string_literal: true

require_relative "test_helper"

class EvidenceContractsTest < Minitest::Test
  REQUEST_SHA = "a" * 64

  def request
    {
      "schema_version" => "after-four-gate-c2-successor-build-request-v1",
      "status" => "OWNER_AUTHORIZATION_B_REQUIRED",
      "request_id" => "POS-2A-B2-TOPOLOGY-C-GATE-C2-SUCCESSOR-BUILD-3",
      "preparation_baseline" => "a" * 40,
      "source_commit" => "b" * 40,
      "source_manifest_sha256" => "c" * 64,
      "build_context_sha256" => "d" * 64,
      "condition_contract_sha256" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("condition_contract_sha256"),
      "command_contract_sha256" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("command_contract_sha256"),
      "v8_candidate_sha256" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("v8_candidate_sha256"),
      "package_b_pre_attestation_ballot_sha256" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("package_b_pre_attestation_ballot_sha256"),
      "package_b_post_attestation_ballot_sha256" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("package_b_post_attestation_ballot_sha256"),
      "base_runner_image_digest" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("base_runner_image_digest"),
      "postgres_image_digest" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("postgres_image_digest"),
      "postgres_version" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("postgres_version"),
      "platform" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("platform"),
      "target_image_tag" => "after-four-b2-topology-c-successor:gate-c2-successor-build-3",
      "evidence_root" => "/Users/tad/.codex/evidence/after_four_pos_2a_gate_c2_successor_build_bbbbbbb_authorized_1",
      "context_materialization_command" => [
        "tools/gate_c2/bin/prepare-build-context", "/Users/tad/project/after_four", "b" * 40,
        "/Users/tad/.codex/evidence/after_four_pos_2a_gate_c2_successor_build_bbbbbbb_authorized_1/build-context"
      ],
      "authorization_validation_command_template" => [
        "tools/gate_c2/bin/validate-successor-build-decision",
        "docs/research/pos-2a-gate-c2-successor/successor-build-request.json",
        "<EXACT_BUILD_REQUEST_SHA256>",
        "/Users/tad/.codex/evidence/after_four_pos_2a_gate_c2_successor_build_bbbbbbb_authorized_1/build-context",
        "<OWNER_DECISION_JSON>", "<EXACT_OWNER_DECISION_SHA256>"
      ],
      "build_command" => [
        "docker", "buildx", "build", "--platform", "linux/arm64", "--file",
        "/Users/tad/.codex/evidence/after_four_pos_2a_gate_c2_successor_build_bbbbbbb_authorized_1/build-context/tools/gate_c2/runner/Dockerfile",
        "--tag", "after-four-b2-topology-c-successor:gate-c2-successor-build-3",
        "--load", "--no-cache", "--pull=false", "--provenance=true", "--sbom=true",
        "/Users/tad/.codex/evidence/after_four_pos_2a_gate_c2_successor_build_bbbbbbb_authorized_1/build-context"
      ],
      "required_pre_build_controls" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_ARRAYS.fetch("required_pre_build_controls"),
      "required_post_build_controls" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_ARRAYS.fetch("required_post_build_controls"),
      "operation_limit" => "ONE_EXACT_BUILD_AFTER_FRESH_PREFLIGHT_AND_EXACT_OWNER_AUTHORIZATION_B",
      "required_outputs" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_ARRAYS.fetch("required_outputs"),
      "approved_exceptions" => AfterFour::GateC2::HostControls::AuthorizationBPackage::APPROVED_EXCEPTIONS,
      "explicitly_not_authorized" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_ARRAYS.fetch("explicitly_not_authorized")
    }
  end

  def request_bytes(value = request)
    JSON.pretty_generate(value) + "\n"
  end

  def scan_configuration(evidence)
    canonical_json(
      "schema_version" => "after-four-gate-c2-scan-configuration-v1",
      "image_digest" => evidence.fetch("image_digest"),
      "platform" => evidence.fetch("platform"),
      "scanner" => evidence.fetch("scanner"),
      "sbom_generator" => evidence.fetch("sbom_generator"),
      "vulnerability_database_identity" => evidence.dig("vulnerability_database", "identity"),
      "raw_report_sha256" => evidence.fetch("raw_report_sha256"),
      "sbom_sha256" => evidence.fetch("sbom_sha256")
    )
  end

  def test_prepares_pending_authorization_b_package_without_issuing_decision
    bytes = request_bytes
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
    bytes = request_bytes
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
    bytes = request_bytes(malformed)
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
        build_request_bytes: bytes,
        expected_build_request_sha256: Digest::SHA256.hexdigest(bytes)
      )
    end
    assert_equal "BUILD_REQUEST_SCHEMA_INVALID", error.code

    weakened_bytes = request_bytes(request.merge("explicitly_not_authorized" => ["NONE"]))
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
        build_request_bytes: weakened_bytes,
        expected_build_request_sha256: Digest::SHA256.hexdigest(weakened_bytes)
      )
    end
    assert_equal "BUILD_REQUEST_SCHEMA_INVALID", error.code

    extra_bytes = request_bytes(request.merge("unexpected" => true))
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
        build_request_bytes: extra_bytes,
        expected_build_request_sha256: Digest::SHA256.hexdigest(extra_bytes)
      )
    end
    assert_equal "BUILD_REQUEST_SCHEMA_INVALID", error.code

    compact_bytes = canonical_json(request)
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
        build_request_bytes: compact_bytes,
        expected_build_request_sha256: Digest::SHA256.hexdigest(compact_bytes)
      )
    end
    assert_equal "BUILD_REQUEST_SCHEMA_INVALID", error.code
  end

  def test_image_scan_contract_keeps_candidate_pending_and_validates_exact_post_build_evidence
    raw_report = JSON.generate("matches" => []) + "\n"
    sbom = JSON.generate("spdxVersion" => "SPDX-2.3", "packages" => []) + "\n"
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
      "scan_configuration_sha256" => nil,
      "raw_report_sha256" => Digest::SHA256.hexdigest(raw_report),
      "sbom_sha256" => Digest::SHA256.hexdigest(sbom),
      "scan_started_at" => "2026-11-30T00:01:00Z",
      "scan_completed_at" => "2026-11-30T00:02:00Z",
      "findings" => {
        "critical" => 0, "high" => 0, "unfixed" => 0, "disputed" => 0,
        "application" => 0, "os" => 0, "runtime" => 0, "base_image" => 0
      },
      "suppressions" => []
    )
    configuration = scan_configuration(evidence)
    evidence = evidence.merge("scan_configuration_sha256" => Digest::SHA256.hexdigest(configuration))
    validation = {
      expected_image_digest: evidence.fetch("image_digest"), expected_platform: "linux/arm64",
      expected_severity_threshold: "HIGH", maximum_database_age_seconds: 432_000,
      verification_time: "2026-11-30T00:03:00Z",
      expected_scanner: evidence.fetch("scanner"), expected_sbom_generator: evidence.fetch("sbom_generator"),
      expected_database_identity: evidence.dig("vulnerability_database", "identity"),
      scan_configuration_bytes: configuration, raw_report_bytes: raw_report, sbom_bytes: sbom
    }
    assert AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(evidence, **validation)

    bad = evidence.merge("image_digest" => "runner@sha256:#{'5' * 64}")
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        bad, **validation
      )
    end
    assert_equal "IMAGE_SCAN_DIGEST_MISMATCH", error.code

    high_report = JSON.generate("matches" => [{ "vulnerability" => { "severity" => "High" } }]) + "\n"
    over_threshold = evidence.merge(
      "raw_report_sha256" => Digest::SHA256.hexdigest(high_report),
      "findings" => evidence.fetch("findings").merge("high" => 1)
    )
    high_configuration = scan_configuration(over_threshold)
    over_threshold = over_threshold.merge("scan_configuration_sha256" => Digest::SHA256.hexdigest(high_configuration))
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        over_threshold, **validation.merge(raw_report_bytes: high_report, scan_configuration_bytes: high_configuration)
      )
    end
    assert_equal "IMAGE_SCAN_THRESHOLD_EXCEEDED", error.code

    missing_configuration = evidence.reject { |key, _value| key == "scan_configuration_sha256" }
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(missing_configuration, **validation)
    end
    assert_equal "IMAGE_SCAN_EVIDENCE_INVALID", error.code

    wrong_platform = evidence.merge("platform" => "linux/amd64")
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        wrong_platform, **validation
      )
    end
    assert_equal "IMAGE_SCAN_PLATFORM_MISMATCH", error.code

    stale = evidence.merge("vulnerability_database" => evidence.fetch("vulnerability_database").merge("updated_at" => "2026-11-20T00:00:00Z"))
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(stale, **validation)
    end
    assert_equal "IMAGE_SCAN_DATABASE_STALE", error.code

    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        evidence, **validation.merge(raw_report_bytes: "tampered")
      )
    end
    assert_equal "IMAGE_SCAN_RAW_REPORT_MISMATCH", error.code

    critical_report = JSON.generate(
      "matches" => [{ "vulnerability" => { "severity" => "Critical" } }]
    ) + "\n"
    critical_evidence = evidence.merge("raw_report_sha256" => Digest::SHA256.hexdigest(critical_report))
    critical_configuration = scan_configuration(critical_evidence)
    critical_evidence = critical_evidence.merge("scan_configuration_sha256" => Digest::SHA256.hexdigest(critical_configuration))
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        critical_evidence,
        **validation.merge(raw_report_bytes: critical_report, scan_configuration_bytes: critical_configuration)
      )
    end
    assert_equal "IMAGE_SCAN_FINDINGS_MISMATCH", error.code

    suppressed = evidence.merge("suppressions" => [{ "authority_artifact_sha256" => "9" * 64 }])
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(suppressed, **validation)
    end
    assert_equal "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED", error.code

    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        evidence, **validation.merge(expected_scanner: evidence.fetch("scanner").merge("version" => "unapproved"))
      )
    end
    assert_equal "IMAGE_SCAN_SCANNER_MISMATCH", error.code
  end
end
