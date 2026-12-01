# frozen_string_literal: true

require_relative "../test/test_helper"

class RunnerEntrypointAuthorizationIntegrationTest < Minitest::Test
  RUNNER_IMAGE = "after-four-b2-topology-c-runner@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f"

  def test_installed_entrypoint_rejects_core_only_decision_without_delegated_provenance
    skip "set AFTER_FOUR_RUN_GATE_C2_PREPARATION_INTEGRATION=1" unless ENV["AFTER_FOUR_RUN_GATE_C2_PREPARATION_INTEGRATION"] == "1"

    Dir.mktmpdir("gate-c2-entrypoint-auth-") do |directory|
      contract = Pathname(directory)
      manifest_bytes = canonical_json(manifest)
      manifest_sha = Digest::SHA256.hexdigest(manifest_bytes)
      candidate_bytes = canonical_json(candidate(manifest_sha))
      candidate_sha = Digest::SHA256.hexdigest(candidate_bytes)
      stale_decision = canonical_json(decision(
        "candidate_sha256" => "0" * 64,
        "execution_manifest_sha256" => manifest_sha
      ))
      files = {
        "candidate.json" => candidate_bytes,
        "candidate.sha256" => "#{candidate_sha}\n",
        "execution-manifest.json" => manifest_bytes,
        "execution-manifest.sha256" => "#{manifest_sha}\n",
        "authorization-c-core.json" => stale_decision,
        "authorization-c-core.sha256" => "#{Digest::SHA256.hexdigest(stale_decision)}\n"
      }
      files.each do |name, bytes|
        path = contract.join(name)
        path.binwrite(bytes)
        path.chmod(0o444)
      end

      result = AfterFour::GateC2::DockerCLI.new.run([
        "run", "--rm", "--network", "none", "--read-only", "--cap-drop", "ALL",
        "--security-opt", "no-new-privileges", "--user", "10001:10001",
        "--mount", "type=bind,source=#{contract},target=/opt/after-four/contract,readonly",
        "--mount", "type=bind,source=#{File.expand_path('../lib/after_four', __dir__)},target=/usr/local/lib/after_four,readonly",
        "--mount", "type=bind,source=#{File.expand_path('../bin/after-four-gate-c2-runner', __dir__)},target=/usr/local/bin/after-four-gate-c2-runner,readonly",
        "--entrypoint", "/usr/local/bin/after-four-gate-c2-runner", RUNNER_IMAGE, "validate-package"
      ], allowed_statuses: (0..255).to_a)
      assert_equal 10, result.exit_status, result.stderr
      assert_includes result.stderr, "CONTRACT_MISSING"
    end
  end

  private

  def candidate(manifest_sha)
    {
      "schema_version" => "after-four-gate-c2-candidate-v1", "status" => "AUTHORIZATION_C_REQUIRED",
      "decision_id" => SYNTHETIC_DECISION_ID, "attestation_token" => SYNTHETIC_TOKEN,
      "execution_manifest_sha256" => manifest_sha, "repository_head" => "1" * 40,
      "source_manifest_sha256" => "2" * 64, "build_context_sha256" => "3" * 64,
      "build_request_sha256" => "9" * 64,
      "v8_candidate_sha256" => AfterFour::GateC2::ExecutionPackage::V8_CANDIDATE,
      "runner_image_digest" => "after-four-gate-c2-successor@sha256:#{'4' * 64}",
      "platform_manifest_digest" => "sha256:#{'0' * 64}",
      "postgres_image_digest" => AfterFour::GateC2::ExecutionPackage::POSTGRES_IMAGE,
      "postgres_version" => "18.7", "sbom_sha256" => "5" * 64,
      "image_scan_evidence_sha256" => "0" * 64,
      "build_evidence_manifest_sha256" => "6" * 64,
      "host_orchestrator_version" => AfterFour::GateC2::VERSION,
      "condition_contract_sha256" => "7" * 64, "command_contract_sha256" => "8" * 64,
      "package_b_pre_attestation_ballot_sha256" => AfterFour::GateC2::ExecutionPackage::PRE_ATTESTATION_BALLOT,
      "package_b_post_attestation_ballot_sha256" => AfterFour::GateC2::ExecutionPackage::POST_ATTESTATION_BALLOT,
      "authorization_b_decision_sha256" => "a" * 64,
      "delegation_sha256" => "b" * 64, "delegated_decision_record_sha256" => "c" * 64,
      "authorization_b_envelope_sha256" => "d" * 64,
      "authorization_b_recorded_exceptions" => AfterFour::GateC2::ExecutionPackage::RECORDED_EXCEPTIONS
    }
  end

  def manifest
    prefix = "af-gate-c2-synthetic"
    {
      "schema_version" => "after-four-gate-c2-execution-manifest-v1", "status" => "READY_FOR_AUTHORIZATION_C",
      "decision_id" => SYNTHETIC_DECISION_ID, "attestation_token" => SYNTHETIC_TOKEN,
      "repository_head" => "1" * 40,
      "runner_image_digest" => "after-four-gate-c2-successor@sha256:#{'4' * 64}",
      "postgres_image_digest" => AfterFour::GateC2::ExecutionPackage::POSTGRES_IMAGE,
      "postgres_version" => "18.7", "platform" => "linux/arm64",
      "resources" => {
        "prefix" => prefix, "network" => "#{prefix}-network", "postgres_container" => "#{prefix}-postgres",
        "runner_container" => "#{prefix}-runner", "postgres_data_volume" => "#{prefix}-postgres-data",
        "bootstrap_secret_volume" => "#{prefix}-bootstrap-secret", "runner_secret_volume" => "#{prefix}-runner-secret",
        "contract_volume" => "#{prefix}-contract", "work_volume" => "#{prefix}-work",
        "evidence_volume" => "#{prefix}-evidence"
      },
      "databases" => {
        "migration" => "af_gate_c2_migration", "spec_control" => "af_gate_c2_spec_control",
        "structure" => "af_gate_c2_structure",
        "pool" => (1..AfterFour::GateC2::ExecutionPackage::PROOF_POOL_SIZE).map do |n|
          format("af_gate_c2_synthetic_pool_%02d", n)
        end
      },
      "roles" => {
        "bootstrap" => "af_gate_c2_bootstrap", "migration" => "af_gate_c2_migration_role",
        "runtime" => "af_gate_c2_runtime_role"
      },
      "actions" => AfterFour::GateC2::ExecutionPackage::ACTIONS,
      "conditions" => AfterFour::GateC2::ExecutionPackage::CONDITIONS,
      "evidence" => { "destination" => "/synthetic/not-real" },
      "limits" => {
        "command_timeout_seconds" => 900, "execution_timeout_seconds" => 7200,
        "cpus" => 2, "memory_bytes" => 4_294_967_296, "pids" => 512
      },
      "immutable_inputs" => {
        "source_manifest_sha256" => "2" * 64, "build_context_sha256" => "3" * 64,
        "build_request_sha256" => "9" * 64,
        "v8_candidate_sha256" => AfterFour::GateC2::ExecutionPackage::V8_CANDIDATE,
        "sbom_sha256" => "5" * 64, "build_evidence_manifest_sha256" => "6" * 64,
        "image_scan_evidence_sha256" => "0" * 64, "platform_manifest_digest" => "sha256:#{'0' * 64}",
        "delegation_sha256" => "b" * 64, "delegated_decision_record_sha256" => "c" * 64,
        "authorization_b_envelope_sha256" => "d" * 64,
        "host_orchestrator_version" => AfterFour::GateC2::VERSION,
        "condition_contract_sha256" => "7" * 64, "command_contract_sha256" => "8" * 64
      }
    }
  end
end
