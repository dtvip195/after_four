# frozen_string_literal: true

require_relative "test_helper"

class FinalizeSuccessorPackageTest < Minitest::Test
  def test_script_rejects_six_field_authorization_b_without_delegated_provenance
    Dir.mktmpdir do |directory|
      config_path = File.join(directory, "config.json")
      request_path = File.join(directory, "build-request.json")
      decision_path = File.join(directory, "authorization-b.json")
      output = File.join(directory, "package")
      request = build_request
      request_bytes = JSON.generate(request) + "\n"
      decision_bytes = JSON.generate(
        "status" => "GATE_C2_SUCCESSOR_BUILD_AUTHORIZED",
        "request_id" => request.fetch("request_id"),
        "build_request_sha256" => Digest::SHA256.hexdigest(request_bytes),
        "source_commit" => request.fetch("source_commit"),
        "source_manifest_sha256" => request.fetch("source_manifest_sha256"),
        "build_context_sha256" => request.fetch("build_context_sha256")
      ) + "\n"
      File.binwrite(request_path, request_bytes)
      File.binwrite(decision_path, decision_bytes)
      File.binwrite(config_path, JSON.generate(config(
        request_path: request_path, request_sha256: Digest::SHA256.hexdigest(request_bytes),
        decision_path: decision_path, decision_sha256: Digest::SHA256.hexdigest(decision_bytes)
      )) + "\n")
      stdout, stderr, status = Open3.capture3(
        File.expand_path("../bin/finalize-successor-package", __dir__),
        config_path, output, "--allow-synthetic-test-fixtures"
      )

      refute status.success?, "legacy core-only finalization unexpectedly succeeded: #{stdout}"
      assert_includes stderr, "configuration keys invalid"
      refute File.exist?(output)
    end
  end

  def test_script_rejects_tampered_authorization_b_before_creating_output
    Dir.mktmpdir do |directory|
      config_path = File.join(directory, "config.json")
      request_path = File.join(directory, "build-request.json")
      decision_path = File.join(directory, "authorization-b.json")
      output = File.join(directory, "package")
      request = build_request
      request_bytes = JSON.generate(request) + "\n"
      valid_decision_bytes = JSON.generate(
        "status" => "GATE_C2_SUCCESSOR_BUILD_AUTHORIZED",
        "request_id" => request.fetch("request_id"),
        "build_request_sha256" => Digest::SHA256.hexdigest(request_bytes),
        "source_commit" => request.fetch("source_commit"),
        "source_manifest_sha256" => request.fetch("source_manifest_sha256"),
        "build_context_sha256" => request.fetch("build_context_sha256")
      ) + "\n"
      File.binwrite(request_path, request_bytes)
      File.binwrite(decision_path, valid_decision_bytes.sub("AUTHORIZED", "TAMPERED"))
      File.binwrite(config_path, JSON.generate(config(
        request_path: request_path, request_sha256: Digest::SHA256.hexdigest(request_bytes),
        decision_path: decision_path, decision_sha256: Digest::SHA256.hexdigest(valid_decision_bytes)
      )) + "\n")

      _stdout, _stderr, status = Open3.capture3(
        File.expand_path("../bin/finalize-successor-package", __dir__),
        config_path, output, "--allow-synthetic-test-fixtures"
      )

      refute status.success?
      refute File.exist?(output)
    end
  end

  private

  def build_request
    {
      "request_id" => "SYNTHETIC-TEST-BUILD-1",
      "source_commit" => "1" * 40,
      "source_manifest_sha256" => "2" * 64,
      "build_context_sha256" => "3" * 64
    }
  end

  def config(request_path:, request_sha256:, decision_path:, decision_sha256:)
    {
      "schema_version" => "after-four-gate-c2-finalization-input-v1",
      "repository_head" => "1" * 40,
      "source_manifest_sha256" => "2" * 64,
      "build_context_sha256" => "3" * 64,
      "build_request_sha256" => request_sha256,
      "authorization_b_build_request_path" => request_path,
      "authorization_b_decision_path" => decision_path,
      "authorization_b_decision_sha256" => decision_sha256,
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
