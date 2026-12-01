# frozen_string_literal: true

require "open3"
require_relative "test_helper"

class DelegatedAuthorityTest < Minitest::Test
  CLI = File.expand_path("../bin/after-four-gate-c2-delegated-authority", __dir__)
  DECISION_PACKAGE = File.expand_path(
    "../../../docs/research/pos-2a-gate-c2-successor/delegated-decision-package.json", __dir__
  )
  PACKAGE_ROOT = File.dirname(DECISION_PACKAGE)
  REPOSITORY_ROOT = File.expand_path("../../..", __dir__)

  def test_public_cli_validates_an_active_scope_bound_delegation
    Dir.mktmpdir("delegated-authority-test") do |directory|
      delegation_path = File.join(directory, "delegation.json")
      revocations_path = File.join(directory, "revocations.json")
      delegation_bytes = canonical_json(delegation)
      File.binwrite(delegation_path, delegation_bytes)
      File.binwrite(revocations_path, canonical_json(revocations))

      stdout, stderr, status = Open3.capture3(
        CLI, "validate-delegation", delegation_path, Digest::SHA256.hexdigest(delegation_bytes),
        revocations_path, "2026-12-01T12:00:00+09:00"
      )

      assert status.success?, stderr
      assert_empty stderr
      assert_equal(
        {
          "status" => "DELEGATION_VALID",
          "delegation_id" => "AF-POS-2A-GATE-C2-DELEGATION-1",
          "principal_id" => "codex",
          "workstream" => "AFTER_FOUR_POS_2A_B2_TOPOLOGY_C_GATE_C2"
        },
        JSON.parse(stdout)
      )
    end
  end

  def test_public_cli_validates_seven_ordered_delegated_decisions
    Dir.mktmpdir("delegated-decisions-test") do |directory|
      delegation_path = File.join(directory, "delegation.json")
      revocations_path = File.join(directory, "revocations.json")
      decisions_path = File.join(directory, "decisions.json")
      delegation_bytes = canonical_json(delegation)
      decisions_bytes = canonical_json(decision_record(Digest::SHA256.hexdigest(delegation_bytes)))
      package_sha256 = Digest::SHA256.file(DECISION_PACKAGE).hexdigest
      File.binwrite(delegation_path, delegation_bytes)
      File.binwrite(revocations_path, canonical_json(revocations))
      File.binwrite(decisions_path, decisions_bytes)

      stdout, stderr, status = Open3.capture3(
        CLI, "validate-decisions", delegation_path, Digest::SHA256.hexdigest(delegation_bytes),
        revocations_path, DECISION_PACKAGE, package_sha256, decisions_path,
        Digest::SHA256.hexdigest(decisions_bytes), "2026-12-01T12:00:00+09:00"
      )

      assert status.success?, stderr
      assert_empty stderr
      assert_equal "DELEGATED_DECISIONS_VALID", JSON.parse(stdout).fetch("status")
      assert_equal 7, JSON.parse(stdout).fetch("decision_count")
      assert_equal Digest::SHA256.hexdigest(decisions_bytes), JSON.parse(stdout).fetch("decision_record_sha256")
    end
  end

  def test_public_cli_rejects_absent_wrong_principal_scope_expiry_and_revocation
    Dir.mktmpdir("delegation-rejection-test") do |directory|
      revocations_path = File.join(directory, "revocations.json")
      File.binwrite(revocations_path, canonical_json(revocations))
      _stdout, stderr, status = Open3.capture3(
        CLI, "validate-delegation", File.join(directory, "missing.json"), "0" * 64,
        revocations_path, "2026-12-01T12:00:00+09:00"
      )
      refute status.success?
      assert_includes stderr, "DELEGATION_INPUT_UNREADABLE"

      {
        "wrong-principal" => delegation.merge(
          "delegated_principal" => delegation.fetch("delegated_principal").merge("type" => "OWNER")
        ),
        "scope-escalation" => delegation.merge("workstream" => "ALL_AFTER_FOUR_WORKSTREAMS")
      }.each do |name, value|
        path = File.join(directory, "#{name}.json")
        bytes = canonical_json(value)
        File.binwrite(path, bytes)
        _stdout, error, result = Open3.capture3(
          CLI, "validate-delegation", path, Digest::SHA256.hexdigest(bytes), revocations_path,
          "2026-12-01T12:00:00+09:00"
        )
        refute result.success?
        assert_includes error, "DELEGATION_SCHEMA_INVALID"
      end

      delegation_path = File.join(directory, "delegation.json")
      delegation_bytes = canonical_json(delegation)
      File.binwrite(delegation_path, delegation_bytes)
      _stdout, expired_error, expired = Open3.capture3(
        CLI, "validate-delegation", delegation_path, Digest::SHA256.hexdigest(delegation_bytes),
        revocations_path, "2027-01-01T00:00:00+09:00"
      )
      refute expired.success?
      assert_includes expired_error, "DELEGATION_EXPIRED"

      revoked = revocations.merge("revoked_delegation_ids" => ["AF-POS-2A-GATE-C2-DELEGATION-1"])
      File.binwrite(revocations_path, canonical_json(revoked))
      _stdout, revoked_error, revoked_status = Open3.capture3(
        CLI, "validate-delegation", delegation_path, Digest::SHA256.hexdigest(delegation_bytes),
        revocations_path, "2026-12-01T12:00:00+09:00"
      )
      refute revoked_status.success?
      assert_includes revoked_error, "DELEGATION_REVOKED"
    end
  end

  def test_public_cli_issues_request_bound_authorization_b_once
    Dir.mktmpdir("delegated-authorization-b-test") do |directory|
      delegation_path = File.join(directory, "delegation.json")
      revocations_path = File.join(directory, "revocations.json")
      decisions_path = File.join(directory, "decisions.json")
      state_path = File.join(directory, "authorization-state.json")
      core_path = File.join(directory, "authorization-b-core.json")
      context_path = File.join(directory, "build-context")
      output_path = File.join(directory, "authorization-b")
      request_path = File.join(directory, "successor-build-request.json")
      canonical_request = JSON.parse(File.binread(File.join(PACKAGE_ROOT, "successor-build-request.json")))
      delegation_bytes = canonical_json(delegation)
      delegation_sha256 = Digest::SHA256.hexdigest(delegation_bytes)
      File.binwrite(delegation_path, delegation_bytes)
      File.binwrite(revocations_path, canonical_json(revocations))
      File.binwrite(state_path, canonical_json(initial_authorization_state))
      _context_stdout, context_stderr, context_status = Open3.capture3(
        File.join(REPOSITORY_ROOT, "tools/gate_c2/bin/prepare-build-context"),
        REPOSITORY_ROOT, canonical_request.fetch("source_commit"), context_path
      )
      assert context_status.success?, context_stderr
      base_image_digest, base_platform_digest = create_synthetic_base_layout(
        File.join(directory, "historical-base-oci")
      )
      request = canonical_request.merge(
        "base_runner_image_digest" => base_image_digest,
        "base_runner_platform_manifest_digest" => base_platform_digest
      )
      binding = AfterFour::GateC2::BuildContextBinding.new(context_root: context_path)
      request["build_command_template"] = canonical_request.fetch("build_command_template").dup
      base_index = request.fetch("build_command_template").index("--build-context") + 1
      request.fetch("build_command_template")[base_index] =
        "gate-c2-historical-base=oci-layout://<ABSOLUTE_EVIDENCE_ROOT>/historical-base-oci@#{base_image_digest.split('@').last}"
      File.binwrite(request_path, JSON.pretty_generate(request) + "\n")
      request_sha256 = Digest::SHA256.file(request_path).hexdigest
      core_bytes = canonical_json(
        "status" => "GATE_C2_SUCCESSOR_BUILD_AUTHORIZED",
        "request_id" => request.fetch("request_id"),
        "build_request_sha256" => request_sha256,
        "source_commit" => request.fetch("source_commit"),
        "source_manifest_sha256" => request.fetch("source_manifest_sha256"),
        "build_context_sha256" => request.fetch("build_context_sha256")
      )
      File.binwrite(core_path, core_bytes)
      package_path = File.join(directory, "decision-package.json")
      package = JSON.parse(File.binread(DECISION_PACKAGE)).merge(
        "build_request_sha256" => request_sha256,
        "proposed_authorization_b_decision_sha256" => Digest::SHA256.hexdigest(core_bytes),
        "review_wrapper_sha256" => "8" * 64
      )
      File.binwrite(package_path, JSON.pretty_generate(package) + "\n")
      decisions_bytes = canonical_json(decision_record(delegation_sha256, package_path: package_path))
      File.binwrite(decisions_path, decisions_bytes)

      stdout, stderr, status = Open3.capture3(
        CLI, "issue-b", delegation_path, delegation_sha256, revocations_path,
        package_path, Digest::SHA256.file(package_path).hexdigest,
        decisions_path, Digest::SHA256.hexdigest(decisions_bytes),
        request_path, request_sha256, context_path,
        core_path, Digest::SHA256.hexdigest(core_bytes), state_path, output_path,
        "AF-POS-2A-GATE-C2-AUTH-B-1", "2026-12-01T12:05:00+09:00", "2026-12-02T12:05:00+09:00"
      )

      assert status.success?, stderr
      assert_empty stderr
      result = JSON.parse(stdout)
      assert_equal "DELEGATED_AUTHORIZATION_B_ISSUED", result.fetch("status")
      assert_equal Digest::SHA256.file(File.join(output_path, "authorization-b-envelope.json")).hexdigest,
                   result.fetch("authorization_envelope_sha256")
      state = JSON.parse(File.binread(state_path))
      assert_equal 1, state.fetch("entries").length
      assert_equal "ISSUED", state.fetch("entries").fetch(0).fetch("status")
      assert_equal result.fetch("authorization_envelope_sha256"), state.fetch("entries").fetch(0).fetch("artifact_sha256")

      _duplicate_stdout, duplicate_stderr, duplicate_status = Open3.capture3(
        CLI, "issue-b", delegation_path, delegation_sha256, revocations_path,
        package_path, Digest::SHA256.file(package_path).hexdigest,
        decisions_path, Digest::SHA256.hexdigest(decisions_bytes),
        request_path, request_sha256, context_path,
        core_path, Digest::SHA256.hexdigest(core_bytes), state_path, File.join(directory, "duplicate-b"),
        "AF-POS-2A-GATE-C2-AUTH-B-2", "2026-12-01T12:05:30+09:00", "2026-12-02T12:05:30+09:00"
      )
      refute duplicate_status.success?
      assert_includes duplicate_stderr, "AUTHORIZATION_DUPLICATE_ISSUANCE"

      validator = File.join(REPOSITORY_ROOT, "tools/gate_c2/bin/validate-successor-build-decision")
      _legacy_stdout, legacy_stderr, legacy_status = Open3.capture3(
        validator, request_path, request_sha256, context_path,
        core_path, Digest::SHA256.hexdigest(core_bytes)
      )
      refute legacy_status.success?
      assert_includes legacy_stderr, "usage:"

      validation_stdout, validation_stderr, validation_status = Open3.capture3(
        validator, request_path, request_sha256, context_path,
        core_path, Digest::SHA256.hexdigest(core_bytes), output_path, state_path,
        "2026-12-01T12:06:00+09:00", "ISSUED"
      )
      assert validation_status.success?, validation_stderr
      assert_empty validation_stderr
      assert_equal "PASS", JSON.parse(validation_stdout).fetch("status")

      consume_stdout, consume_stderr, consume_status = Open3.capture3(
        CLI, "consume-b", output_path, state_path, "2026-12-01T12:07:00+09:00"
      )
      assert consume_status.success?, consume_stderr
      assert_empty consume_stderr
      assert_equal "DELEGATED_AUTHORIZATION_B_CONSUMED", JSON.parse(consume_stdout).fetch("status")
      consumed_state = JSON.parse(File.binread(state_path)).fetch("entries").fetch(0)
      assert_equal "CONSUMED", consumed_state.fetch("status")
      assert_equal "2026-12-01T12:07:00+09:00", consumed_state.fetch("consumed_at")

      _replay_stdout, replay_stderr, replay_status = Open3.capture3(
        CLI, "consume-b", output_path, state_path, "2026-12-01T12:08:00+09:00"
      )
      refute replay_status.success?
      assert_includes replay_stderr, "AUTHORIZATION_STATE_MISMATCH"

      finalization_config_path = File.join(directory, "finalization-config.json")
      execution_package_path = File.join(directory, "execution-package")
      scan_fixture = write_scan_fixture(directory)
      File.binwrite(
        finalization_config_path,
        canonical_json(finalization_config(
          request: request,
          request_path: request_path,
          context_path: context_path,
          core_path: core_path,
          core_sha256: Digest::SHA256.hexdigest(core_bytes),
          authority_path: output_path,
          state_path: state_path,
          evidence_destination: File.join(directory, "gate-evidence"),
          image_scan_evidence_sha256: scan_fixture.fetch("image_scan_evidence_sha256")
        ))
      )
      finalize_stdout, finalize_stderr, finalize_status = Open3.capture3(
        File.join(REPOSITORY_ROOT, "tools/gate_c2/bin/finalize-successor-package"),
        finalization_config_path, execution_package_path, "--allow-synthetic-test-fixtures"
      )
      assert finalize_status.success?, finalize_stderr
      finalized = JSON.parse(finalize_stdout)
      candidate = JSON.parse(File.binread(File.join(execution_package_path, "candidate.json")))
      assert_equal result.fetch("authorization_envelope_sha256"),
                   candidate.fetch("authorization_b_envelope_sha256")
      assert_equal delegation_sha256, candidate.fetch("delegation_sha256")
      assert_equal Digest::SHA256.hexdigest(decisions_bytes), candidate.fetch("delegated_decision_record_sha256")
      assert_equal "AUTHORIZATION_C_REQUIRED", finalized.fetch("status")

      manifest_sha256 = finalized.fetch("execution_manifest_sha256")
      candidate_sha256 = finalized.fetch("candidate_sha256")
      authorization_c_core_path = File.join(directory, "authorization-c-core.json")
      authorization_c_core_bytes = canonical_json(
        "status" => "GATE_C2_EXECUTION_AUTHORIZED",
        "decision_id" => candidate.fetch("decision_id"),
        "attestation_token" => candidate.fetch("attestation_token"),
        "candidate_sha256" => candidate_sha256,
        "execution_manifest_sha256" => manifest_sha256
      )
      File.binwrite(authorization_c_core_path, authorization_c_core_bytes)
      authorization_c_path = File.join(directory, "authorization-c")
      authorization_c_config_path = File.join(directory, "authorization-c-config.json")
      File.binwrite(
        authorization_c_config_path,
        canonical_json(authorization_c_config(
          delegation_path: delegation_path,
          delegation_sha256: delegation_sha256,
          revocations_path: revocations_path,
          decision_package_path: package_path,
          decisions_path: decisions_path,
          decisions_sha256: Digest::SHA256.hexdigest(decisions_bytes),
          authority_b_path: output_path,
          state_path: state_path,
          execution_package_path: execution_package_path,
          candidate_sha256: candidate_sha256,
          manifest_sha256: manifest_sha256,
          core_path: authorization_c_core_path,
          core_sha256: Digest::SHA256.hexdigest(authorization_c_core_bytes),
          scan_fixture: scan_fixture,
          output_path: authorization_c_path
        ))
      )
      authorization_c_stdout, authorization_c_stderr, authorization_c_status = Open3.capture3(
        CLI, "issue-c", authorization_c_config_path
      )
      assert authorization_c_status.success?, authorization_c_stderr
      assert_empty authorization_c_stderr
      authorization_c_result = JSON.parse(authorization_c_stdout)
      assert_equal "DELEGATED_AUTHORIZATION_C_ISSUED", authorization_c_result.fetch("status")
      c_state = JSON.parse(File.binread(state_path)).fetch("entries").last
      assert_equal "AUTHORIZATION_C", c_state.fetch("authorization_type")
      assert_equal "ISSUED", c_state.fetch("status")

      host_contract_path = File.join(directory, "host-contract")
      assemble_host_contract(
        host_contract_path,
        execution_package_path: execution_package_path,
        authorization_c_path: authorization_c_path,
        state_path: state_path
      )
      host_cli = File.join(REPOSITORY_ROOT, "tools/gate_c2/bin/after-four-gate-c2-host")
      _legacy_host_stdout, legacy_host_stderr, legacy_host_status = Open3.capture3(
        host_cli, "validate", host_contract_path
      )
      refute legacy_host_status.success?
      assert_includes legacy_host_stderr, "usage:"

      host_stdout, host_stderr, host_status = Open3.capture3(
        host_cli, "validate", host_contract_path, state_path, "2026-12-01T12:11:00+09:00"
      )
      assert host_status.success?, host_stderr
      assert_empty host_stderr
      assert_equal "PASS", JSON.parse(host_stdout).fetch("status")
    end
  end

  private

  def delegation
    {
      "schema_version" => "after-four-gate-c2-delegation-v1",
      "status" => "ACTIVE",
      "delegation_id" => "AF-POS-2A-GATE-C2-DELEGATION-1",
      "delegated_principal" => {
        "type" => "DELEGATED_DECISION_OWNER",
        "id" => "codex",
        "display_name" => "Codex"
      },
      "workstream" => "AFTER_FOUR_POS_2A_B2_TOPOLOGY_C_GATE_C2",
      "source" => {
        "type" => "OWNER_PROVIDED_CONVERSATION_INSTRUCTION",
        "reference" => "AFTER FOUR POS-2A — FULL DELEGATED AUTHORITY, IMPLEMENTATION AND GATE C2 COMPLETION",
        "sha256" => "1" * 64,
        "authentication" => "REPOSITORY_RECORDED_SHA256_NOT_CRYPTOGRAPHIC_OWNER_SIGNATURE"
      },
      "lifecycle" => {
        "effective_at" => "2026-12-01T00:00:00+09:00",
        "expires_at" => "2026-12-31T23:59:59+09:00",
        "clock_assurance" => "LOCAL_SYSTEM_CLOCK_UNATTESTED"
      },
      "permitted_actions" => %w[
        RECORD_GATE_C2_DECISIONS ISSUE_AUTHORIZATION_B BUILD_SUCCESSOR_IMAGE
        ISSUE_AUTHORIZATION_C EXECUTE_GATE_C2
      ],
      "prohibited_actions" => %w[
        IMPERSONATE_OWNER MODIFY_PRODUCTION DELETE_UNRELATED_RESOURCES EXPAND_WORKSTREAM_SCOPE
      ],
      "residual_limitations" => [
        "OWNER_SOURCE_IS_HASH_BOUND_BUT_NOT_CRYPTOGRAPHICALLY_AUTHENTICATED",
        "LOCAL_CLOCK_IS_NOT_A_TRUSTED_TIMESTAMP_AUTHORITY",
        "REPOSITORY_STATE_CANNOT_PREVENT_REPLAY_OUTSIDE_THIS_CONTROLLED_WORKSPACE"
      ]
    }
  end

  def revocations
    {
      "schema_version" => "after-four-gate-c2-delegation-revocations-v1",
      "workstream" => "AFTER_FOUR_POS_2A_B2_TOPOLOGY_C_GATE_C2",
      "revoked_delegation_ids" => [],
      "recorded_at" => "2026-12-01T00:00:00+09:00",
      "assurance" => "REPOSITORY_CONTROLLED_NOT_EXTERNAL_AUTHORITY"
    }
  end

  def create_synthetic_base_layout(root_path)
    root = Pathname(root_path)
    blobs = root.join("blobs/sha256")
    blobs.mkpath
    config_bytes = JSON.generate("architecture" => "arm64", "os" => "linux")
    config_sha256 = Digest::SHA256.hexdigest(config_bytes)
    blobs.join(config_sha256).binwrite(config_bytes)
    platform_bytes = JSON.generate(
      "schemaVersion" => 2,
      "mediaType" => "application/vnd.oci.image.manifest.v1+json",
      "config" => {
        "mediaType" => "application/vnd.oci.image.config.v1+json",
        "digest" => "sha256:#{config_sha256}",
        "size" => config_bytes.bytesize
      },
      "layers" => []
    )
    platform_sha256 = Digest::SHA256.hexdigest(platform_bytes)
    blobs.join(platform_sha256).binwrite(platform_bytes)
    nested_index_bytes = JSON.generate(
      "schemaVersion" => 2,
      "mediaType" => "application/vnd.oci.image.index.v1+json",
      "manifests" => [{
        "mediaType" => "application/vnd.oci.image.manifest.v1+json",
        "digest" => "sha256:#{platform_sha256}",
        "size" => platform_bytes.bytesize,
        "platform" => { "architecture" => "arm64", "os" => "linux" }
      }]
    )
    index_sha256 = Digest::SHA256.hexdigest(nested_index_bytes)
    blobs.join(index_sha256).binwrite(nested_index_bytes)
    root.join("index.json").binwrite(JSON.generate(
      "schemaVersion" => 2,
      "mediaType" => "application/vnd.oci.image.index.v1+json",
      "manifests" => [{
        "mediaType" => "application/vnd.oci.image.index.v1+json",
        "digest" => "sha256:#{index_sha256}",
        "size" => nested_index_bytes.bytesize
      }]
    ))
    root.join("oci-layout").binwrite(JSON.generate("imageLayoutVersion" => "1.0.0"))
    ["synthetic-base@sha256:#{index_sha256}", "sha256:#{platform_sha256}"]
  end

  def decision_record(delegation_sha256, package_path: DECISION_PACKAGE)
    package = JSON.parse(File.binread(package_path))
    outcomes = %w[
      ACCEPT_WITH_RECORDED_LIMITATION
      ACCEPT_UNVERIFIED_PROVENANCE_EXCEPTION
      ACCEPT_HISTORICAL_CUSTODY_EXCEPTION
      ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS
      ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS
      APPROVE_RECOMMENDED_SCAN_POLICY_WITH_PINNED_ASSETS_REQUIRED
      PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE
    ]
    {
      "schema_version" => "after-four-gate-c2-delegated-decision-record-v1",
      "status" => "DELEGATED_DECISIONS_COMPLETE",
      "workstream" => "AFTER_FOUR_POS_2A_B2_TOPOLOGY_C_GATE_C2",
      "delegation_sha256" => delegation_sha256,
      "delegated_principal_id" => "codex",
      "decision_package_sha256" => Digest::SHA256.file(package_path).hexdigest,
      "bindings" => {
        "source_commit" => package.fetch("build_source_commit"),
        "source_manifest_sha256" => package.fetch("source_manifest_sha256"),
        "build_context_sha256" => package.fetch("build_context_sha256"),
        "build_request_sha256" => package.fetch("build_request_sha256"),
        "proposed_authorization_b_decision_sha256" => package.fetch("proposed_authorization_b_decision_sha256"),
        "review_wrapper_sha256" => package.fetch("review_wrapper_sha256")
      },
      "decisions" => package.fetch("decisions").each_with_index.map do |entry, index|
        {
          "sequence" => index + 1,
          "decision_id" => entry.fetch("id"),
          "outcome" => outcomes.fetch(index),
          "delegated_principal_id" => "codex",
          "delegation_sha256" => delegation_sha256,
          "decided_at" => "2026-12-01T12:00:00+09:00",
          "evidence_sha256" => [Digest::SHA256.file(package_path).hexdigest],
          "rationale" => "Synthetic public-contract test rationale with exact bounded scope.",
          "alternatives_considered" => ["DECLINE_OR_DEFER"],
          "residual_risks" => ["SYNTHETIC_TEST_ONLY"],
          "preconditions" => ["EXACT_BINDINGS_REMAIN_VALID"],
          "consequence" => index == 6 ? "SEPARATE_AUTHORIZATION_B_ISSUANCE_MAY_PROCEED" : "BOUNDED_POLICY_DECISION_ONLY",
          "permitted_actions" => ["CONTINUE_EXACT_GATE_C2_CHAIN"],
          "prohibited_actions" => ["EXPAND_SCOPE"]
        }
      end
    }
  end

  def initial_authorization_state
    {
      "schema_version" => "after-four-gate-c2-authorization-state-v1",
      "workstream" => "AFTER_FOUR_POS_2A_B2_TOPOLOGY_C_GATE_C2",
      "entries" => [],
      "assurance" => "LOCAL_ATOMIC_LEDGER_NOT_GLOBALLY_AUTHORITATIVE"
    }
  end

  def finalization_config(
    request:, request_path:, context_path:, core_path:, core_sha256:, authority_path:, state_path:,
    evidence_destination:, image_scan_evidence_sha256:
  )
    {
      "schema_version" => "after-four-gate-c2-finalization-input-v1",
      "repository_head" => request.fetch("source_commit"),
      "source_manifest_sha256" => request.fetch("source_manifest_sha256"),
      "build_context_sha256" => request.fetch("build_context_sha256"),
      "build_request_sha256" => Digest::SHA256.file(request_path).hexdigest,
      "authorization_b_build_request_path" => request_path,
      "authorization_b_decision_path" => core_path,
      "authorization_b_decision_sha256" => core_sha256,
      "authorization_b_build_context_path" => context_path,
      "delegated_authority_b_directory" => authority_path,
      "delegated_authorization_state_path" => state_path,
      "delegated_authorization_validation_time" => "2026-12-01T12:09:00+09:00",
      "runner_image_digest" => "runner@sha256:#{'5' * 64}",
      "platform_manifest_digest" => "sha256:#{'4' * 64}",
      "postgres_image_digest" => AfterFour::GateC2::ExecutionPackage::POSTGRES_IMAGE,
      "postgres_version" => "18.7",
      "sbom_sha256" => "6" * 64,
      "image_scan_evidence_sha256" => image_scan_evidence_sha256,
      "build_evidence_manifest_sha256" => "7" * 64,
      "decision_id" => "SYNTHETIC_TEST_ONLY_DECISION",
      "attestation_token" => "SYNTHETIC_TEST_ONLY_TOKEN",
      "host_orchestrator_version" => AfterFour::GateC2::VERSION,
      "condition_contract_sha256" => "8" * 64,
      "command_contract_sha256" => "9" * 64,
      "evidence_destination" => evidence_destination,
      "resource_prefix" => "synthetic-gate-c2",
      "command_timeout_seconds" => 900,
      "execution_timeout_seconds" => 7200,
      "cpus" => 2,
      "memory_bytes" => 4_294_967_296,
      "pids" => 512
    }
  end

  def write_scan_fixture(directory)
    image_digest = "runner@sha256:#{'5' * 64}"
    platform_manifest_digest = "sha256:#{'4' * 64}"
    database_status = {
      "schemaVersion" => "v6.1.3",
      "from" => "https://toolbox-data.anchore.io/grype/databases/listing.json",
      "built" => "2026-11-30T00:00:00Z",
      "path" => "/var/lib/grype/db/6",
      "valid" => true
    }
    database_status_bytes = canonical_json(database_status)
    raw_report_bytes = canonical_json(
      "matches" => [],
      "ignoredMatches" => [],
      "source" => { "type" => "sbom-file", "target" => "evidence/successor.syft.json" },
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
    )
    syft_sbom_bytes = canonical_json(
      "artifacts" => [],
      "source" => {
        "type" => "image",
        "metadata" => {
          "repoDigests" => [image_digest],
          "manifestDigest" => platform_manifest_digest,
          "os" => "linux",
          "architecture" => "arm64"
        }
      }
    )
    spdx_sbom_bytes = canonical_json("spdxVersion" => "SPDX-2.3", "packages" => [])
    evidence = {
      "schema_version" => "after-four-gate-c2-image-scan-evidence-v4",
      "status" => "COMPLETE",
      "platform" => "linux/arm64",
      "severity_threshold" => "HIGH",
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
      "raw_report_sha256" => Digest::SHA256.hexdigest(raw_report_bytes),
      "syft_sbom_sha256" => Digest::SHA256.hexdigest(syft_sbom_bytes),
      "spdx_sbom_sha256" => Digest::SHA256.hexdigest(spdx_sbom_bytes),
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
    }
    configuration_bytes = canonical_json(
      "schema_version" => "after-four-gate-c2-scan-configuration-v4",
      "image_digest" => image_digest,
      "platform" => "linux/arm64",
      "platform_manifest_digest" => platform_manifest_digest,
      "scanner" => evidence.fetch("scanner"),
      "sbom_generator" => evidence.fetch("sbom_generator"),
      "vulnerability_database_identity" => evidence.dig("vulnerability_database", "identity"),
      "database_status_sha256" => evidence.dig("vulnerability_database", "status_sha256"),
      "syft_sbom_path" => "evidence/successor.syft.json",
      "raw_report_sha256" => evidence.fetch("raw_report_sha256"),
      "syft_sbom_sha256" => evidence.fetch("syft_sbom_sha256"),
      "spdx_sbom_sha256" => evidence.fetch("spdx_sbom_sha256")
    )
    evidence["scan_configuration_sha256"] = Digest::SHA256.hexdigest(configuration_bytes)
    paths = {
      "image_scan_evidence_path" => File.join(directory, "image-scan-evidence.json"),
      "database_status_path" => File.join(directory, "grype-db-status.json"),
      "scan_configuration_path" => File.join(directory, "scan-configuration.json"),
      "raw_report_path" => File.join(directory, "grype-report.json"),
      "syft_sbom_path" => File.join(directory, "successor.syft.json"),
      "spdx_sbom_path" => File.join(directory, "successor.spdx.json")
    }
    File.binwrite(paths.fetch("image_scan_evidence_path"), JSON.pretty_generate(evidence) + "\n")
    File.binwrite(paths.fetch("database_status_path"), database_status_bytes)
    File.binwrite(paths.fetch("scan_configuration_path"), configuration_bytes)
    File.binwrite(paths.fetch("raw_report_path"), raw_report_bytes)
    File.binwrite(paths.fetch("syft_sbom_path"), syft_sbom_bytes)
    File.binwrite(paths.fetch("spdx_sbom_path"), spdx_sbom_bytes)
    paths.merge(
      "image_scan_evidence_sha256" => Digest::SHA256.file(paths.fetch("image_scan_evidence_path")).hexdigest,
      "image_digest" => image_digest,
      "platform_manifest_digest" => platform_manifest_digest
    )
  end

  def authorization_c_config(
    delegation_path:, delegation_sha256:, revocations_path:, decision_package_path: DECISION_PACKAGE,
    decisions_path:, decisions_sha256:,
    authority_b_path:, state_path:, execution_package_path:, candidate_sha256:, manifest_sha256:,
    core_path:, core_sha256:, scan_fixture:, output_path:
  )
    {
      "schema_version" => "after-four-gate-c2-delegated-authorization-c-input-v1",
      "delegation_path" => delegation_path,
      "delegation_sha256" => delegation_sha256,
      "revocations_path" => revocations_path,
      "decision_package_path" => decision_package_path,
      "decision_package_sha256" => Digest::SHA256.file(decision_package_path).hexdigest,
      "decision_record_path" => decisions_path,
      "decision_record_sha256" => decisions_sha256,
      "authorization_b_directory" => authority_b_path,
      "authorization_state_path" => state_path,
      "candidate_path" => File.join(execution_package_path, "candidate.json"),
      "candidate_sha256" => candidate_sha256,
      "execution_manifest_path" => File.join(execution_package_path, "execution-manifest.json"),
      "execution_manifest_sha256" => manifest_sha256,
      "authorization_c_core_path" => core_path,
      "authorization_c_core_sha256" => core_sha256,
      "image_scan_evidence_path" => scan_fixture.fetch("image_scan_evidence_path"),
      "image_scan_evidence_sha256" => scan_fixture.fetch("image_scan_evidence_sha256"),
      "maximum_database_age_seconds" => 432_000,
      "verification_time" => "2026-12-01T03:10:00Z",
      "expected_scanner" => { "name" => "grype", "version" => "0.121.3", "binary_sha256" => "6" * 64 },
      "expected_sbom_generator" => { "name" => "syft", "version" => "1.57.2", "binary_sha256" => "7" * 64 },
      "expected_database_identity" => "sha256:#{'2' * 64}",
      "database_status_path" => scan_fixture.fetch("database_status_path"),
      "scan_configuration_path" => scan_fixture.fetch("scan_configuration_path"),
      "raw_report_path" => scan_fixture.fetch("raw_report_path"),
      "syft_sbom_path" => scan_fixture.fetch("syft_sbom_path"),
      "spdx_sbom_path" => scan_fixture.fetch("spdx_sbom_path"),
      "authorization_id" => "AF-POS-2A-GATE-C2-AUTH-C-1",
      "issued_at" => "2026-12-01T12:10:00+09:00",
      "expires_at" => "2026-12-02T12:10:00+09:00",
      "output_directory" => output_path
    }
  end

  def assemble_host_contract(path, execution_package_path:, authorization_c_path:, state_path:)
    root = Pathname(path)
    root.mkdir
    files = {
      "candidate.json" => File.binread(File.join(execution_package_path, "candidate.json")),
      "candidate.sha256" => File.binread(File.join(execution_package_path, "candidate.sha256")),
      "execution-manifest.json" => File.binread(File.join(execution_package_path, "execution-manifest.json")),
      "execution-manifest.sha256" => File.binread(File.join(execution_package_path, "execution-manifest.sha256")),
      "authorization-c-core.json" => File.binread(File.join(authorization_c_path, "authorization-c-core.json")),
      "authorization-c-core.sha256" => File.binread(File.join(authorization_c_path, "authorization-c-core.sha256")),
      "delegation.json" => File.binread(File.join(authorization_c_path, "delegation.json")),
      "delegation.sha256" => File.binread(File.join(authorization_c_path, "delegation.sha256")),
      "delegation-revocations.json" => File.binread(File.join(authorization_c_path, "delegation-revocations.json")),
      "decision-package.json" => File.binread(File.join(authorization_c_path, "decision-package.json")),
      "decision-package.sha256" => File.binread(File.join(authorization_c_path, "decision-package.sha256")),
      "delegated-decisions.json" => File.binread(File.join(authorization_c_path, "delegated-decisions.json")),
      "delegated-decisions.sha256" => File.binread(File.join(authorization_c_path, "delegated-decisions.sha256")),
      "authorization-c-envelope.json" => File.binread(File.join(authorization_c_path, "authorization-c-envelope.json")),
      "authorization-c-envelope.sha256" => File.binread(File.join(authorization_c_path, "authorization-c-envelope.sha256")),
      "authorization-state.json" => File.binread(state_path),
      "image-scan-evidence.json" => File.binread(File.join(authorization_c_path, "image-scan-evidence.json")),
      "image-scan-evidence.sha256" => File.binread(File.join(authorization_c_path, "image-scan-evidence.sha256"))
    }
    files.each do |name, bytes|
      file = root.join(name)
      file.binwrite(bytes)
      file.chmod(0o444)
    end
  end
end
