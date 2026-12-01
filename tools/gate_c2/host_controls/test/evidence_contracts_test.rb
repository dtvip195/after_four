# frozen_string_literal: true

require_relative "test_helper"

class EvidenceContractsTest < Minitest::Test
  REQUEST_SHA = "a" * 64

  def grype_actual_output_cases
    path = Pathname(__dir__).join("fixtures/grype-0.121.3-actual-output-cases.json")
    JSON.parse(path.binread, allow_duplicate_key: false)
  end

  def request
    {
      "schema_version" => "after-four-gate-c2-successor-build-request-v2",
      "status" => "DELEGATED_AUTHORIZATION_B_REQUIRED",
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
      "base_runner_platform_manifest_digest" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("base_runner_platform_manifest_digest"),
      "buildkit_frontend_image_digest" => "docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e",
      "buildkit_frontend_platform_manifest_digest" => "sha256:c8678869a83fab70232869ba24acc1c0be661f4d65135c0eeacb6a8e78420fdd",
      "sbom_scanner_image_digest" => "docker/buildkit-syft-scanner@sha256:873a7458c3c8ac8e32c7b796c10e1600b07b963d2aa000a72a2d97aaaa2d6315",
      "sbom_scanner_platform_manifest_digest" => "sha256:eecdb89c2cd84b80868ea748063edb7225576994dbeac439c6b831092eeb4bff",
      "sbom_scanner_version" => "1.12.1",
      "sbom_scanner_syft_version" => "1.51.0",
      "build_toolchain_identity_sha256" => "9" * 64,
      "syft_version" => "1.57.2",
      "syft_binary_sha256" => "a55d46242c69903c31c10fdceb4579a9f712280b6994001949f8ef634558a99f",
      "grype_version" => "0.121.3",
      "grype_binary_sha256" => "13904166719c73277fe6b1ebc2636063627b802302787f5831ad4a545a9b93ab",
      "postgres_image_digest" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("postgres_image_digest"),
      "postgres_version" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("postgres_version"),
      "platform" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_VALUES.fetch("platform"),
      "target_image_tag" => "after-four-b2-topology-c-successor:gate-c2-successor-build-3",
      "evidence_root_token" => "<ABSOLUTE_EVIDENCE_ROOT>",
      "context_materialization_command_template" => [
        "tools/gate_c2/bin/prepare-build-context", "<REPOSITORY_ROOT>", "b" * 40,
        "<ABSOLUTE_EVIDENCE_ROOT>/build-context"
      ],
      "authorization_validation_command_template" => [
        "tools/gate_c2/bin/validate-successor-build-decision",
        "docs/research/pos-2a-gate-c2-successor/successor-build-request.json",
        "<EXACT_BUILD_REQUEST_SHA256>",
        "<BUILD_CONTEXT>",
        "<BUILD_TOOLCHAIN_IDENTITY_JSON>",
        "<AUTHORIZATION_B_CORE_JSON>", "<EXACT_AUTHORIZATION_B_CORE_SHA256>",
        "<DELEGATED_AUTHORITY_B_DIRECTORY>", "<AUTHORIZATION_STATE>",
        "<VALIDATION_TIME>", "ISSUED"
      ],
      "build_command_template" => [
        "docker", "buildx", "build", "--platform", "linux/arm64", "--file",
        "<BUILD_CONTEXT>/tools/gate_c2/runner/Dockerfile",
        "--tag", "after-four-b2-topology-c-successor:gate-c2-successor-build-3",
        "--build-context",
        "gate-c2-historical-base=oci-layout://<ABSOLUTE_EVIDENCE_ROOT>/historical-base-oci@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f",
        "--load", "--no-cache", "--pull=false", "--network=none", "--provenance=true",
        "--attest", "type=sbom,generator=docker/buildkit-syft-scanner@sha256:873a7458c3c8ac8e32c7b796c10e1600b07b963d2aa000a72a2d97aaaa2d6315",
        "<BUILD_CONTEXT>"
      ],
      "required_pre_build_controls" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_ARRAYS.fetch("required_pre_build_controls"),
      "required_post_build_controls" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_ARRAYS.fetch("required_post_build_controls"),
      "operation_limit" => "ONE_EXACT_BUILD_AFTER_FRESH_PREFLIGHT_AND_EXACT_DELEGATED_AUTHORIZATION_B",
      "required_outputs" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_ARRAYS.fetch("required_outputs"),
      "recorded_exceptions_pending_decision" => AfterFour::GateC2::HostControls::AuthorizationBPackage::RECORDED_EXCEPTIONS,
      "explicitly_not_authorized" => AfterFour::GateC2::HostControls::AuthorizationBPackage::IMMUTABLE_ARRAYS.fetch("explicitly_not_authorized")
    }
  end

  def request_bytes(value = request)
    JSON.pretty_generate(value) + "\n"
  end

  def scan_configuration(evidence)
    canonical_json(
      "schema_version" => "after-four-gate-c2-scan-configuration-v4",
      "image_digest" => evidence.fetch("image_digest"),
      "platform" => evidence.fetch("platform"),
      "platform_manifest_digest" => evidence.fetch("platform_manifest_digest"),
      "scanner" => evidence.fetch("scanner"),
      "sbom_generator" => evidence.fetch("sbom_generator"),
      "vulnerability_database_identity" => evidence.dig("vulnerability_database", "identity"),
      "database_status_sha256" => evidence.dig("vulnerability_database", "status_sha256"),
      "syft_sbom_path" => "evidence/successor.syft.json",
      "raw_report_sha256" => evidence.fetch("raw_report_sha256"),
      "syft_sbom_sha256" => evidence.fetch("syft_sbom_sha256"),
      "spdx_sbom_sha256" => evidence.fetch("spdx_sbom_sha256")
    )
  end

  def database_status
    {
      "schemaVersion" => "v6.1.3",
      "from" => "https://toolbox-data.anchore.io/grype/databases/listing.json",
      "built" => "2026-11-30T00:00:00Z",
      "path" => "/var/lib/grype/db/6",
      "valid" => true
    }
  end

  def scan_report(matches:, target: "evidence/successor.syft.json")
    JSON.generate(
      "matches" => matches,
      "ignoredMatches" => [],
      "source" => { "type" => "sbom-file", "target" => target },
      "descriptor" => {
        "name" => "grype",
        "version" => "0.121.3",
        "configuration" => {
          "include-matcher-suppressions" => true,
          "ignore" => [],
          "only-fixed" => false,
          "only-notfixed" => false,
          "ignore-wontfix" => "",
          "vex-documents" => [],
          "vex-add" => []
        },
        "db" => {
          "status" => database_status,
          "providers" => {
            "nvd" => { "captured" => "2026-11-30T00:00:00Z", "input" => "sha256:#{'a' * 64}" }
          }
        }
      }
    ) + "\n"
  end

  def syft_sbom(image_digest:, platform_manifest_digest:, platform:, artifacts: [])
    operating_system, architecture = platform.split("/", 2)
    JSON.generate(
      "artifacts" => artifacts,
      "source" => {
        "type" => "image",
        "metadata" => {
          "repoDigests" => [image_digest],
          "manifestDigest" => platform_manifest_digest,
          "os" => operating_system,
          "architecture" => architecture
        }
      }
    ) + "\n"
  end

  def test_prepares_pending_authorization_b_package_without_issuing_decision
    bytes = request_bytes
    package = AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
      build_request_bytes: bytes,
      expected_build_request_sha256: Digest::SHA256.hexdigest(bytes)
    )

    assert_equal "PENDING_DELEGATED_AUTHORIZATION_B_ISSUANCE", package.fetch("status")
    assert_equal "NOT_AUTHORIZED", package.fetch("authority")
    assert_equal request.fetch("recorded_exceptions_pending_decision"),
                 package.fetch("recorded_exceptions_pending_decision")
    refute package.key?("approved_exceptions")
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
    malformed = request.merge("recorded_exceptions_pending_decision" => "not-an-array")
    bytes = request_bytes(malformed)
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
        build_request_bytes: bytes,
        expected_build_request_sha256: Digest::SHA256.hexdigest(bytes)
      )
    end
    assert_equal "BUILD_REQUEST_SCHEMA_INVALID", error.code

    duplicate_bytes = request_bytes.sub('  "status":', '  "status": "WRONG",\n  "status":')
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
        build_request_bytes: duplicate_bytes,
        expected_build_request_sha256: Digest::SHA256.hexdigest(duplicate_bytes)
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
    image_digest = "runner@sha256:#{'1' * 64}"
    platform_manifest_digest = "sha256:#{'8' * 64}"
    platform = "linux/arm64"
    raw_report = scan_report(matches: [])
    database_status_bytes = canonical_json(database_status)
    syft_sbom = syft_sbom(
      image_digest: image_digest, platform_manifest_digest: platform_manifest_digest,
      platform: platform
    )
    spdx_sbom = JSON.generate("spdxVersion" => "SPDX-2.3", "packages" => []) + "\n"
    pending = AfterFour::GateC2::HostControls::ImageScanContract.pending(
      platform: platform, severity_threshold: "HIGH"
    )
    assert_equal "PENDING_SUCCESSOR_IMAGE", pending.fetch("status")
    assert_equal "after-four-gate-c2-image-scan-evidence-v4", pending.fetch("schema_version")

    evidence = pending.merge(
      "status" => "COMPLETE",
      "image_digest" => image_digest,
      "platform_manifest_digest" => platform_manifest_digest,
      "scanner" => { "name" => "grype", "version" => "0.121.3", "binary_sha256" => "6" * 64 },
      "sbom_generator" => { "name" => "syft", "version" => "1.57.2", "binary_sha256" => "7" * 64 },
      "vulnerability_database" => {
        "identity" => "sha256:#{'2' * 64}",
        "status_sha256" => Digest::SHA256.hexdigest(database_status_bytes),
        "schema_version" => "v6.1.3",
        "provider_names" => ["nvd"],
        "built_at" => "2026-11-30T00:00:00Z"
      },
      "scan_configuration_sha256" => nil,
      "raw_report_sha256" => Digest::SHA256.hexdigest(raw_report),
      "syft_sbom_sha256" => Digest::SHA256.hexdigest(syft_sbom),
      "spdx_sbom_sha256" => Digest::SHA256.hexdigest(spdx_sbom),
      "scan_started_at" => "2026-11-30T00:01:00Z",
      "scan_completed_at" => "2026-11-30T00:02:00Z",
      "findings" => {
        "severity" => { "unknown" => 0, "negligible" => 0, "low" => 0, "medium" => 0, "high" => 0, "critical" => 0 },
        "fix_state" => { "unknown" => 0, "fixed" => 0, "not-fixed" => 0, "wont-fix" => 0 },
        "artifact_type" => {},
        "artifact_language" => {}
      },
      "ignored_matches_state" => "PRESENT_EMPTY",
      "suppressions" => []
    )
    configuration = scan_configuration(evidence)
    evidence = evidence.merge("scan_configuration_sha256" => Digest::SHA256.hexdigest(configuration))
    validation = {
      expected_image_digest: evidence.fetch("image_digest"), expected_platform: "linux/arm64",
      expected_platform_manifest_digest: platform_manifest_digest,
      expected_severity_threshold: "HIGH", maximum_database_age_seconds: 432_000,
      verification_time: "2026-11-30T00:03:00Z",
      expected_scanner: evidence.fetch("scanner"), expected_sbom_generator: evidence.fetch("sbom_generator"),
      expected_database_identity: evidence.dig("vulnerability_database", "identity"),
      database_status_bytes: database_status_bytes,
      scan_configuration_bytes: configuration, raw_report_bytes: raw_report,
      syft_sbom_bytes: syft_sbom, spdx_sbom_bytes: spdx_sbom
    }
    assert AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(evidence, **validation)

    # Grype 0.121.3 preserves the original Syft image metadata when it reads a
    # Syft JSON SBOM, and serializes an unset ignore list as JSON null. These
    # are the exact field shapes observed in the pinned Build 9 report.
    pinned_report_value = JSON.parse(raw_report)
    pinned_report_value["source"] = {
      "type" => "image",
      "target" => JSON.parse(syft_sbom).fetch("source").fetch("metadata")
    }
    pinned_report_value.fetch("descriptor").fetch("configuration")["ignore"] = nil
    pinned_report = JSON.generate(pinned_report_value) + "\n"
    pinned_evidence = evidence.merge(
      "raw_report_sha256" => Digest::SHA256.hexdigest(pinned_report)
    )
    pinned_configuration = scan_configuration(pinned_evidence)
    pinned_evidence = pinned_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(pinned_configuration)
    )
    assert AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
      pinned_evidence,
      **validation.merge(raw_report_bytes: pinned_report, scan_configuration_bytes: pinned_configuration)
    )

    unsupported_report_value = JSON.parse(pinned_report)
    unsupported_report_value.fetch("descriptor")["version"] = "0.122.0"
    unsupported_report = JSON.generate(unsupported_report_value) + "\n"
    unsupported_scanner = evidence.fetch("scanner").merge("version" => "0.122.0")
    unsupported_evidence = evidence.merge(
      "scanner" => unsupported_scanner,
      "raw_report_sha256" => Digest::SHA256.hexdigest(unsupported_report)
    )
    unsupported_configuration = scan_configuration(unsupported_evidence)
    unsupported_evidence = unsupported_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(unsupported_configuration)
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        unsupported_evidence,
        **validation.merge(
          expected_scanner: unsupported_scanner,
          raw_report_bytes: unsupported_report,
          scan_configuration_bytes: unsupported_configuration
        )
      )
    end
    assert_equal "IMAGE_SCAN_REPORT_VERSION_UNSUPPORTED", error.code

    malformed_ignored_value = JSON.parse(pinned_report)
    malformed_ignored_value["ignoredMatches"] = {}
    malformed_ignored_report = JSON.generate(malformed_ignored_value) + "\n"
    malformed_ignored_evidence = evidence.merge(
      "raw_report_sha256" => Digest::SHA256.hexdigest(malformed_ignored_report)
    )
    malformed_ignored_configuration = scan_configuration(malformed_ignored_evidence)
    malformed_ignored_evidence = malformed_ignored_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(malformed_ignored_configuration)
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        malformed_ignored_evidence,
        **validation.merge(
          raw_report_bytes: malformed_ignored_report,
          scan_configuration_bytes: malformed_ignored_configuration
        )
      )
    end
    assert_equal "IMAGE_SCAN_IGNORED_MATCHES_INVALID", error.code

    omitted_report = raw_report.sub('"ignoredMatches":[],', "")
    omitted_evidence = evidence.merge(
      "raw_report_sha256" => Digest::SHA256.hexdigest(omitted_report),
      "ignored_matches_state" => "OMITTED_EMPTY_BY_GRYPE_0_121_3_OMITEMPTY"
    )
    omitted_configuration = scan_configuration(omitted_evidence)
    omitted_evidence = omitted_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(omitted_configuration)
    )
    assert AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
      omitted_evidence,
      **validation.merge(raw_report_bytes: omitted_report, scan_configuration_bytes: omitted_configuration)
    )

    unclassified_omission = omitted_evidence.merge("ignored_matches_state" => "PRESENT_EMPTY")
    unclassified_configuration = scan_configuration(unclassified_omission)
    unclassified_omission = unclassified_omission.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(unclassified_configuration)
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        unclassified_omission,
        **validation.merge(raw_report_bytes: omitted_report, scan_configuration_bytes: unclassified_configuration)
      )
    end
    assert_equal "IMAGE_SCAN_IGNORED_MATCHES_INVALID", error.code

    ignored_report = raw_report.sub(
      '"ignoredMatches":[]',
      '"ignoredMatches":[{"vulnerability":{"id":"CVE-SYNTHETIC"}}]'
    )
    ignored_evidence = evidence.merge(
      "raw_report_sha256" => Digest::SHA256.hexdigest(ignored_report),
      "ignored_matches_state" => "PRESENT_NONEMPTY"
    )
    ignored_configuration = scan_configuration(ignored_evidence)
    ignored_evidence = ignored_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(ignored_configuration)
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        ignored_evidence,
        **validation.merge(raw_report_bytes: ignored_report, scan_configuration_bytes: ignored_configuration)
      )
    end
    assert_equal "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED", error.code

    wontfix_report = raw_report.sub('"ignore-wontfix":""', '"ignore-wontfix":"all"')
    wontfix_evidence = evidence.merge("raw_report_sha256" => Digest::SHA256.hexdigest(wontfix_report))
    wontfix_configuration = scan_configuration(wontfix_evidence)
    wontfix_evidence = wontfix_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(wontfix_configuration)
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        wontfix_evidence,
        **validation.merge(raw_report_bytes: wontfix_report, scan_configuration_bytes: wontfix_configuration)
      )
    end
    assert_equal "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED", error.code

    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        evidence, **validation.merge(expected_platform_manifest_digest: "sha256:#{'9' * 64}")
      )
    end
    assert_equal "IMAGE_SCAN_PLATFORM_DIGEST_MISMATCH", error.code

    malformed_platform_digest = evidence.merge("platform_manifest_digest" => nil)
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        malformed_platform_digest, **validation
      )
    end
    assert_equal "IMAGE_SCAN_PLATFORM_DIGEST_INVALID", error.code

    pretty_database_status_bytes = JSON.pretty_generate(database_status) + "\n"
    pretty_evidence = evidence.merge(
      "vulnerability_database" => evidence.fetch("vulnerability_database").merge(
        "status_sha256" => Digest::SHA256.hexdigest(pretty_database_status_bytes)
      )
    )
    pretty_configuration = scan_configuration(pretty_evidence)
    pretty_evidence = pretty_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(pretty_configuration)
    )
    assert AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
      pretty_evidence,
      **validation.merge(
        database_status_bytes: pretty_database_status_bytes,
        scan_configuration_bytes: pretty_configuration
      )
    )

    wrong_syft_source = syft_sbom.sub(image_digest, "other@sha256:#{'9' * 64}")
    wrong_syft_evidence = evidence.merge(
      "syft_sbom_sha256" => Digest::SHA256.hexdigest(wrong_syft_source)
    )
    wrong_syft_configuration = scan_configuration(wrong_syft_evidence)
    wrong_syft_evidence = wrong_syft_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(wrong_syft_configuration)
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        wrong_syft_evidence,
        **validation.merge(
          syft_sbom_bytes: wrong_syft_source,
          scan_configuration_bytes: wrong_syft_configuration
        )
      )
    end
    assert_equal "IMAGE_SCAN_SYFT_SOURCE_MISMATCH", error.code

    malformed_findings = evidence.merge(
      "findings" => evidence.fetch("findings").merge("severity" => "not-an-object")
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(malformed_findings, **validation)
    end
    assert_equal "IMAGE_SCAN_FINDINGS_INVALID", error.code

    malformed_provider_report = raw_report.sub(
      '"nvd":{"captured":"2026-11-30T00:00:00Z","input":"sha256:',
      '"nvd":{"captured":null,"input":"sha256:'
    )
    malformed_provider_evidence = evidence.merge(
      "raw_report_sha256" => Digest::SHA256.hexdigest(malformed_provider_report)
    )
    malformed_provider_configuration = scan_configuration(malformed_provider_evidence)
    malformed_provider_evidence = malformed_provider_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(malformed_provider_configuration)
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        malformed_provider_evidence,
        **validation.merge(
          raw_report_bytes: malformed_provider_report,
          scan_configuration_bytes: malformed_provider_configuration
        )
      )
    end
    assert_equal "IMAGE_SCAN_DATABASE_PROVIDER_INVALID", error.code

    bad = evidence.merge("image_digest" => "runner@sha256:#{'5' * 64}")
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        bad, **validation
      )
    end
    assert_equal "IMAGE_SCAN_DIGEST_MISMATCH", error.code

    high_match = {
      "vulnerability" => { "severity" => "High", "fix" => { "state" => "not-fixed" } },
      "artifact" => { "id" => "pkg-1", "type" => "gem", "language" => "ruby" }
    }
    high_report = scan_report(matches: [high_match])
    high_syft_sbom = syft_sbom(
      image_digest: image_digest, platform_manifest_digest: platform_manifest_digest,
      platform: platform,
      artifacts: [{ "id" => "pkg-1", "type" => "gem", "language" => "ruby" }]
    )
    over_threshold = evidence.merge(
      "raw_report_sha256" => Digest::SHA256.hexdigest(high_report),
      "syft_sbom_sha256" => Digest::SHA256.hexdigest(high_syft_sbom),
      "findings" => {
        "severity" => evidence.dig("findings", "severity").merge("high" => 1),
        "fix_state" => evidence.dig("findings", "fix_state").merge("not-fixed" => 1),
        "artifact_type" => { "gem" => 1 },
        "artifact_language" => { "ruby" => 1 }
      }
    )
    high_configuration = scan_configuration(over_threshold)
    over_threshold = over_threshold.merge("scan_configuration_sha256" => Digest::SHA256.hexdigest(high_configuration))
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        over_threshold, **validation.merge(
          raw_report_bytes: high_report, syft_sbom_bytes: high_syft_sbom,
          scan_configuration_bytes: high_configuration
        )
      )
    end
    assert_equal "IMAGE_SCAN_THRESHOLD_EXCEEDED", error.code

    missing_configuration = evidence.reject { |key, _value| key == "scan_configuration_sha256" }
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(missing_configuration, **validation)
    end
    assert_equal "IMAGE_SCAN_SCHEMA_INVALID", error.code

    wrong_platform = evidence.merge("platform" => "linux/amd64")
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        wrong_platform, **validation
      )
    end
    assert_equal "IMAGE_SCAN_PLATFORM_MISMATCH", error.code

    stale_status = database_status.merge("built" => "2026-11-20T00:00:00Z")
    stale_status_bytes = canonical_json(stale_status)
    stale = evidence.merge(
      "vulnerability_database" => evidence.fetch("vulnerability_database").merge(
        "status_sha256" => Digest::SHA256.hexdigest(stale_status_bytes),
        "built_at" => "2026-11-20T00:00:00Z"
      )
    )
    stale_report = scan_report(matches: []).sub(JSON.generate(database_status), JSON.generate(stale_status))
    stale = stale.merge("raw_report_sha256" => Digest::SHA256.hexdigest(stale_report))
    stale_configuration = scan_configuration(stale)
    stale = stale.merge("scan_configuration_sha256" => Digest::SHA256.hexdigest(stale_configuration))
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        stale, **validation.merge(
          database_status_bytes: stale_status_bytes, raw_report_bytes: stale_report,
          scan_configuration_bytes: stale_configuration
        )
      )
    end
    assert_equal "IMAGE_SCAN_DATABASE_STALE", error.code

    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        evidence, **validation.merge(raw_report_bytes: "tampered")
      )
    end
    assert_equal "IMAGE_SCAN_RAW_REPORT_MISMATCH", error.code

    critical_report = scan_report(
      matches: [{
        "vulnerability" => { "severity" => "Critical", "fix" => { "state" => "unknown" } },
        "artifact" => { "id" => "pkg-1", "type" => "gem", "language" => "ruby" }
      }]
    )
    critical_syft_sbom = syft_sbom(
      image_digest: image_digest, platform_manifest_digest: platform_manifest_digest,
      platform: platform,
      artifacts: [{ "id" => "pkg-1", "type" => "gem", "language" => "ruby" }]
    )
    critical_evidence = evidence.merge(
      "raw_report_sha256" => Digest::SHA256.hexdigest(critical_report),
      "syft_sbom_sha256" => Digest::SHA256.hexdigest(critical_syft_sbom)
    )
    critical_configuration = scan_configuration(critical_evidence)
    critical_evidence = critical_evidence.merge("scan_configuration_sha256" => Digest::SHA256.hexdigest(critical_configuration))
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        critical_evidence,
        **validation.merge(
          raw_report_bytes: critical_report, syft_sbom_bytes: critical_syft_sbom,
          scan_configuration_bytes: critical_configuration
        )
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

    wrong_source = scan_report(matches: [], target: "different.syft.json")
    source_evidence = evidence.merge("raw_report_sha256" => Digest::SHA256.hexdigest(wrong_source))
    source_configuration = scan_configuration(source_evidence)
    source_evidence = source_evidence.merge("scan_configuration_sha256" => Digest::SHA256.hexdigest(source_configuration))
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        source_evidence,
        **validation.merge(raw_report_bytes: wrong_source, scan_configuration_bytes: source_configuration)
      )
    end
    assert_equal "IMAGE_SCAN_REPORT_SOURCE_MISMATCH", error.code

    unknown_severity_report = scan_report(
      matches: [{
        "vulnerability" => { "severity" => "Unsupported", "fix" => { "state" => "fixed" } },
        "artifact" => { "id" => "pkg-1", "type" => "gem", "language" => "ruby" }
      }]
    )
    linked_syft = syft_sbom(
      image_digest: image_digest, platform_manifest_digest: platform_manifest_digest,
      platform: platform,
      artifacts: [{ "id" => "pkg-1", "type" => "gem", "language" => "ruby" }]
    )
    unknown_severity_evidence = evidence.merge(
      "raw_report_sha256" => Digest::SHA256.hexdigest(unknown_severity_report),
      "syft_sbom_sha256" => Digest::SHA256.hexdigest(linked_syft)
    )
    unknown_configuration = scan_configuration(unknown_severity_evidence)
    unknown_severity_evidence = unknown_severity_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(unknown_configuration)
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        unknown_severity_evidence,
        **validation.merge(
          raw_report_bytes: unknown_severity_report, syft_sbom_bytes: linked_syft,
          scan_configuration_bytes: unknown_configuration
        )
      )
    end
    assert_equal "IMAGE_SCAN_REPORT_INVALID", error.code

    hidden_suppression_report = raw_report.sub(
      '"include-matcher-suppressions":true', '"include-matcher-suppressions":false'
    )
    hidden_suppression_evidence = evidence.merge(
      "raw_report_sha256" => Digest::SHA256.hexdigest(hidden_suppression_report)
    )
    hidden_configuration = scan_configuration(hidden_suppression_evidence)
    hidden_suppression_evidence = hidden_suppression_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(hidden_configuration)
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        hidden_suppression_evidence,
        **validation.merge(
          raw_report_bytes: hidden_suppression_report,
          scan_configuration_bytes: hidden_configuration
        )
      )
    end
    assert_equal "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED", error.code

    mismatched_status = database_status.merge("schemaVersion" => "different")
    mismatched_report = raw_report.sub(JSON.generate(database_status), JSON.generate(mismatched_status))
    mismatched_evidence = evidence.merge(
      "raw_report_sha256" => Digest::SHA256.hexdigest(mismatched_report)
    )
    mismatched_configuration = scan_configuration(mismatched_evidence)
    mismatched_evidence = mismatched_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(mismatched_configuration)
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        mismatched_evidence,
        **validation.merge(
          raw_report_bytes: mismatched_report,
          scan_configuration_bytes: mismatched_configuration
        )
      )
    end
    assert_equal "IMAGE_SCAN_DATABASE_STATUS_MISMATCH", error.code

    duplicate_report = raw_report.sub('"matches":', '"matches":[],"matches":')
    duplicate_evidence = evidence.merge("raw_report_sha256" => Digest::SHA256.hexdigest(duplicate_report))
    duplicate_configuration = scan_configuration(duplicate_evidence)
    duplicate_evidence = duplicate_evidence.merge(
      "scan_configuration_sha256" => Digest::SHA256.hexdigest(duplicate_configuration)
    )
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(
        duplicate_evidence,
        **validation.merge(raw_report_bytes: duplicate_report, scan_configuration_bytes: duplicate_configuration)
      )
    end
    assert_equal "IMAGE_SCAN_EVIDENCE_INVALID", error.code
  end

  def test_grype_0_121_3_regression_fixtures_preserve_actual_clean_and_build_9_shapes
    fixtures = grype_actual_output_cases
    assert_equal "0.121.3", fixtures.dig("scanner", "version")
    assert_equal "13904166719c73277fe6b1ebc2636063627b802302787f5831ad4a545a9b93ab",
                 fixtures.dig("scanner", "binary_sha256")

    actual_clean, actual_build_9, derived_clean = fixtures.fetch("cases")
    assert_equal [0, 3445, 0], fixtures.fetch("cases").map { |entry| entry.fetch("matches_count") }
    assert_equal "OMITTED", actual_clean.fetch("ignored_matches_state")
    assert_equal "PRESENT_NONEMPTY_MATCHER_RULES", actual_clean.fetch("configuration_ignore_state")
    assert_equal 749, actual_build_9.fetch("high_count") + actual_build_9.fetch("critical_count")
    assert_equal "CVE-2023-45853", actual_build_9.fetch("ignored_vulnerability_id")
    assert_equal "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED",
                 actual_build_9.fetch("expected_candidate_contract_result")
    assert_equal "SYNTHETIC_CLEAN_CASE_DERIVED_FROM_ACTUAL_BUILD_9_FIELD_SHAPES",
                 derived_clean.fetch("provenance")
  end
end
