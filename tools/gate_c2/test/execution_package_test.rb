# frozen_string_literal: true

require_relative "test_helper"

class ExecutionPackageTest < Minitest::Test
  def candidate(manifest_sha)
    {
      "schema_version" => "after-four-gate-c2-candidate-v1",
      "status" => "AUTHORIZATION_C_REQUIRED",
      "decision_id" => SYNTHETIC_DECISION_ID,
      "attestation_token" => SYNTHETIC_TOKEN,
      "execution_manifest_sha256" => manifest_sha,
      "repository_head" => "1" * 40,
      "source_manifest_sha256" => "2" * 64,
      "build_context_sha256" => "3" * 64,
      "build_request_sha256" => "9" * 64,
      "v8_candidate_sha256" => AfterFour::GateC2::ExecutionPackage::V8_CANDIDATE,
      "runner_image_digest" => "after-four-gate-c2-successor@sha256:#{'4' * 64}",
      "platform_manifest_digest" => "sha256:#{'0' * 64}",
      "postgres_image_digest" => AfterFour::GateC2::ExecutionPackage::POSTGRES_IMAGE,
      "postgres_version" => "18.7",
      "sbom_sha256" => "5" * 64,
      "image_scan_evidence_sha256" => "0" * 64,
      "build_evidence_manifest_sha256" => "6" * 64,
      "host_orchestrator_version" => AfterFour::GateC2::VERSION,
      "condition_contract_sha256" => "7" * 64,
      "command_contract_sha256" => "8" * 64,
      "package_b_pre_attestation_ballot_sha256" => AfterFour::GateC2::ExecutionPackage::PRE_ATTESTATION_BALLOT,
      "package_b_post_attestation_ballot_sha256" => AfterFour::GateC2::ExecutionPackage::POST_ATTESTATION_BALLOT,
      "authorization_b_decision_sha256" => "a" * 64,
      "delegation_sha256" => "b" * 64,
      "delegated_decision_record_sha256" => "c" * 64,
      "authorization_b_envelope_sha256" => "d" * 64,
      "authorization_b_recorded_exceptions" => AfterFour::GateC2::ExecutionPackage::RECORDED_EXCEPTIONS
    }
  end

  def manifest
    {
      "schema_version" => "after-four-gate-c2-execution-manifest-v1",
      "status" => "READY_FOR_AUTHORIZATION_C",
      "decision_id" => SYNTHETIC_DECISION_ID,
      "attestation_token" => SYNTHETIC_TOKEN,
      "repository_head" => "1" * 40,
      "runner_image_digest" => "after-four-gate-c2-successor@sha256:#{'4' * 64}",
      "postgres_image_digest" => AfterFour::GateC2::ExecutionPackage::POSTGRES_IMAGE,
      "postgres_version" => "18.7",
      "platform" => "linux/arm64",
      "resources" => {
        "prefix" => "af-gate-c2-synthetic",
        "network" => "af-gate-c2-synthetic-network",
        "postgres_container" => "af-gate-c2-synthetic-postgres",
        "runner_container" => "af-gate-c2-synthetic-runner",
        "postgres_data_volume" => "af-gate-c2-synthetic-postgres-data",
        "bootstrap_secret_volume" => "af-gate-c2-synthetic-bootstrap-secret",
        "runner_secret_volume" => "af-gate-c2-synthetic-runner-secret",
        "contract_volume" => "af-gate-c2-synthetic-contract",
        "work_volume" => "af-gate-c2-synthetic-work",
        "evidence_volume" => "af-gate-c2-synthetic-evidence"
      },
      "databases" => {
        "migration" => "af_gate_c2_migration",
        "spec_control" => "af_gate_c2_spec_control",
        "structure" => "af_gate_c2_structure",
        "pool" => (1..AfterFour::GateC2::ExecutionPackage::PROOF_POOL_SIZE).map do |number|
          format("af_gate_c2_synthetic_pool_%02d", number)
        end
      },
      "roles" => {
        "bootstrap" => "af_gate_c2_bootstrap",
        "migration" => "af_gate_c2_migration_role",
        "runtime" => "af_gate_c2_runtime_role"
      },
      "actions" => AfterFour::GateC2::ExecutionPackage::ACTIONS,
      "conditions" => AfterFour::GateC2::ExecutionPackage::CONDITIONS,
      "evidence" => { "destination" => "/synthetic/not-real" },
      "limits" => {
        "command_timeout_seconds" => 900,
        "execution_timeout_seconds" => 7200,
        "cpus" => 2,
        "memory_bytes" => 4_294_967_296,
        "pids" => 512
      },
      "immutable_inputs" => {
        "source_manifest_sha256" => "2" * 64,
        "build_context_sha256" => "3" * 64,
        "build_request_sha256" => "9" * 64,
        "v8_candidate_sha256" => AfterFour::GateC2::ExecutionPackage::V8_CANDIDATE,
        "sbom_sha256" => "5" * 64,
        "build_evidence_manifest_sha256" => "6" * 64,
        "image_scan_evidence_sha256" => "0" * 64,
        "platform_manifest_digest" => "sha256:#{'0' * 64}",
        "delegation_sha256" => "b" * 64,
        "delegated_decision_record_sha256" => "c" * 64,
        "authorization_b_envelope_sha256" => "d" * 64,
        "host_orchestrator_version" => AfterFour::GateC2::VERSION,
        "condition_contract_sha256" => "7" * 64,
        "command_contract_sha256" => "8" * 64
      }
    }
  end

  def test_loads_exact_canonical_candidate_and_manifest_but_rejects_core_only_authorization
    Dir.mktmpdir do |directory|
      manifest_bytes = canonical_json(manifest)
      manifest_sha = Digest::SHA256.hexdigest(manifest_bytes)
      candidate_bytes = canonical_json(candidate(manifest_sha))
      candidate_sha = Digest::SHA256.hexdigest(candidate_bytes)
      candidate_path = File.join(directory, "candidate.json")
      manifest_path = File.join(directory, "manifest.json")
      File.binwrite(candidate_path, candidate_bytes)
      File.binwrite(manifest_path, manifest_bytes)

      package = AfterFour::GateC2::ExecutionPackage.load(
        candidate_path: candidate_path,
        candidate_sha256: candidate_sha,
        manifest_path: manifest_path,
        manifest_sha256: manifest_sha
      )
      decision_bytes = canonical_json(decision(
        "candidate_sha256" => candidate_sha,
        "execution_manifest_sha256" => manifest_sha
      ))

      assert_raises(ArgumentError) do
        package.authorization(
          decision_bytes: decision_bytes,
          decision_sha256: Digest::SHA256.hexdigest(decision_bytes)
        )
      end
    end
  end

  def test_rejects_stale_candidate_manifest_ballot_and_noncanonical_files
    Dir.mktmpdir do |directory|
      manifest_bytes = canonical_json(manifest)
      manifest_sha = Digest::SHA256.hexdigest(manifest_bytes)
      bad_candidate = candidate("9" * 64)
      candidate_path = File.join(directory, "candidate.json")
      manifest_path = File.join(directory, "manifest.json")
      File.binwrite(candidate_path, canonical_json(bad_candidate))
      File.binwrite(manifest_path, manifest_bytes)

      assert_gate_failure("CANDIDATE_MANIFEST_STALE") do
        AfterFour::GateC2::ExecutionPackage.load(
          candidate_path: candidate_path,
          candidate_sha256: Digest::SHA256.file(candidate_path).hexdigest,
          manifest_path: manifest_path,
          manifest_sha256: manifest_sha
        )
      end

      bad_candidate = candidate(manifest_sha)
      bad_candidate["package_b_post_attestation_ballot_sha256"] = "0" * 64
      File.binwrite(candidate_path, canonical_json(bad_candidate))
      assert_gate_failure("CANDIDATE_BALLOT_INVALID") do
        AfterFour::GateC2::ExecutionPackage.load(
          candidate_path: candidate_path,
          candidate_sha256: Digest::SHA256.file(candidate_path).hexdigest,
          manifest_path: manifest_path,
          manifest_sha256: manifest_sha
        )
      end

      File.binwrite(candidate_path, JSON.pretty_generate(candidate(manifest_sha)) + "\n")
      assert_gate_failure("CANDIDATE_CANONICAL_JSON_INVALID") do
        AfterFour::GateC2::ExecutionPackage.load(
          candidate_path: candidate_path,
          candidate_sha256: Digest::SHA256.file(candidate_path).hexdigest,
          manifest_path: manifest_path,
          manifest_sha256: manifest_sha
        )
      end
    end
  end

  def test_rejects_unbounded_or_ambiguous_resource_contracts
    value = manifest
    value["roles"] = value.fetch("roles").merge("migration" => "af_gate_c2_bootstrap")
    manifest_bytes = canonical_json(value)
    manifest_sha = Digest::SHA256.hexdigest(manifest_bytes)

    assert_gate_failure("MANIFEST_ROLES_INVALID") do
      AfterFour::GateC2::ExecutionPackage.new(
        candidate: candidate(manifest_sha),
        manifest: value,
        candidate_sha256: "a" * 64,
        manifest_sha256: manifest_sha
      )
    end
  end

  def test_rejects_host_path_escape_and_non_exact_pool_size
    escaped = JSON.parse(JSON.generate(manifest))
    escaped["evidence"] = { "destination" => "/synthetic/../escape" }
    escaped_bytes = canonical_json(escaped)
    escaped_sha = Digest::SHA256.hexdigest(escaped_bytes)
    assert_gate_failure("MANIFEST_EVIDENCE_INVALID") do
      AfterFour::GateC2::ExecutionPackage.new(
        candidate: candidate(escaped_sha), manifest: escaped,
        candidate_sha256: "a" * 64, manifest_sha256: escaped_sha
      )
    end

    unbounded = JSON.parse(JSON.generate(manifest))
    unbounded["databases"] = unbounded.fetch("databases").merge(
      "pool" => unbounded.dig("databases", "pool") + ["af_gate_c2_synthetic_pool_25"]
    )
    unbounded_bytes = canonical_json(unbounded)
    unbounded_sha = Digest::SHA256.hexdigest(unbounded_bytes)
    assert_gate_failure("MANIFEST_DATABASES_INVALID") do
      AfterFour::GateC2::ExecutionPackage.new(
        candidate: candidate(unbounded_sha), manifest: unbounded,
        candidate_sha256: "a" * 64, manifest_sha256: unbounded_sha
      )
    end
  end
end
