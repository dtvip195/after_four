# frozen_string_literal: true

require_relative "test_helper"

class FinalizeSuccessorPackageTest < Minitest::Test
  def test_script_requires_owner_fields_and_emits_a_strict_bound_synthetic_fixture
    Dir.mktmpdir do |directory|
      config_path = File.join(directory, "config.json")
      output = File.join(directory, "package")
      File.binwrite(config_path, JSON.generate(config) + "\n")
      stdout, stderr, status = Open3.capture3(
        File.expand_path("../bin/finalize-successor-package", __dir__),
        config_path, output, "--allow-synthetic-test-fixtures"
      )

      assert status.success?, stderr
      result = JSON.parse(stdout)
      assert_equal "OWNER_DECISION_REQUIRED", result.fetch("status")
      package = AfterFour::GateC2::ExecutionPackage.load(
        candidate_path: File.join(output, "candidate.json"),
        candidate_sha256: result.fetch("candidate_sha256"),
        manifest_path: File.join(output, "execution-manifest.json"),
        manifest_sha256: result.fetch("execution_manifest_sha256")
      )
      assert_equal AfterFour::GateC2::ExecutionPackage::PROOF_POOL_SIZE,
                   package.manifest.dig("databases", "pool").length
      assert_equal "a" * 64, package.candidate.fetch("authorization_b_decision_sha256")
      assert_equal AfterFour::GateC2::ExecutionPackage::RECORDED_EXCEPTIONS,
                   package.candidate.fetch("authorization_b_accepted_exceptions")
      refute_includes package.manifest.dig("resources", "runner_secret_volume"), "bootstrap"
    end
  end

  private

  def config
    {
      "schema_version" => "after-four-gate-c2-finalization-input-v1",
      "repository_head" => "1" * 40,
      "source_manifest_sha256" => "2" * 64,
      "build_context_sha256" => "3" * 64,
      "build_request_sha256" => "4" * 64,
      "authorization_b_decision_sha256" => "a" * 64,
      "runner_image_digest" => "runner@sha256:#{'5' * 64}",
      "postgres_image_digest" => AfterFour::GateC2::ExecutionPackage::POSTGRES_IMAGE,
      "postgres_version" => "18.7",
      "sbom_sha256" => "6" * 64,
      "build_evidence_manifest_sha256" => "7" * 64,
      "decision_id" => "SYNTHETIC_TEST_ONLY_DECISION",
      "attestation_token" => "SYNTHETIC_TEST_ONLY_TOKEN",
      "host_orchestrator_version" => AfterFour::GateC2::VERSION,
      "condition_contract_sha256" => "8" * 64,
      "command_contract_sha256" => "9" * 64,
      "evidence_destination" => "/synthetic/evidence",
      "resource_prefix" => "synthetic-gate-c2",
      "command_timeout_seconds" => 900,
      "execution_timeout_seconds" => 7200,
      "cpus" => 2,
      "memory_bytes" => 4_294_967_296,
      "pids" => 512
    }
  end
end
