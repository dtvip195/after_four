# frozen_string_literal: true

require_relative "../test/test_helper"
load File.expand_path("../bin/after-four-gate-c2-host", __dir__)

class HostFailurePathsIntegrationTest < Minitest::Test
  Package = Data.define(:manifest, :candidate_sha256, :manifest_sha256)

  class Authorization
    def initialize(reject: false)
      @reject = reject
    end

    def validate!
      raise AfterFour::GateC2::Failure.new("DECISION_BINDING_MISMATCH", "synthetic", 10) if @reject

      true
    end
  end

  class Adapter
    attr_reader :calls, :created_resources, :condition_results

    def initialize(mode:)
      @mode = mode
      @calls = []
      @created_resources = []
      @condition_results = AfterFour::GateC2::ConditionVerifier::IDS.to_h do |id|
        [id, { "status" => "PASS", "evidence" => { "synthetic_integration" => id } }]
      end
    end

    def preflight(_package) = record(:preflight, "status" => "PASS")
    def verify_images(_package) = record(:verify_images, "status" => "PASS")

    def create_resources(_package)
      calls << :create_resources
      created_resources << "synthetic-resource"
    end

    def bootstrap_databases(_package) = record(:bootstrap_databases, "status" => "PASS")

    def run_runner(_package)
      calls << :run_runner
      raise AfterFour::GateC2::Failure.new("COMMAND_FAILED", "synthetic", 40) if @mode == :command_failure

      { "status" => "PASS" }
    end

    def transfer_evidence(_package)
      calls << :transfer_evidence
      if @mode == :transfer_corruption
        raise AfterFour::GateC2::Failure.new("TRANSFER_DESTINATION_HASH_MISMATCH", "synthetic", 50)
      end

      { "status" => "PASS", "manifest_sha256" => "c" * 64 }
    end

    def cleanup(_resources) = record(:cleanup, "status" => "PASS")

    def verify_cleanup(_resources)
      calls << :verify_cleanup
      return { "status" => "FAIL", "residuals" => ["synthetic-resource"] } if @mode == :cleanup_residual

      { "status" => "PASS", "residuals" => [] }
    end

    private

    def record(name, result)
      calls << name
      result
    end
  end

  def test_invalid_binding_blocks_before_fake_host_side_effects
    adapter = Adapter.new(mode: :success)
    result = orchestrate(package("/synthetic/not-written"), adapter, Authorization.new(reject: true))

    assert_equal "BLOCKED", result.status
    assert_equal "DECISION_BINDING_MISMATCH", result.failure_code
    assert_empty adapter.calls
  end

  def test_command_transfer_and_cleanup_failures_persist_hashed_non_pass_results
    expectations = {
      command_failure: "COMMAND_FAILED",
      transfer_corruption: "TRANSFER_DESTINATION_HASH_MISMATCH",
      cleanup_residual: "CLEANUP_VERIFICATION_FAILED"
    }

    Dir.mktmpdir do |directory|
      expectations.each do |mode, code|
        adapter = Adapter.new(mode: mode)
        gate_package = package(File.join(directory, mode.to_s, "evidence"))
        FileUtils.mkdir_p(File.dirname(gate_package.manifest.dig("evidence", "destination")))
        result = orchestrate(gate_package, adapter, Authorization.new)
        identity = AfterFour::GateC2::HostCLI.write_host_result!(gate_package, result)
        bytes = File.binread(identity.fetch("host_result_path"))

        assert_equal "FAIL", result.status
        assert_equal code, result.failure_code
        assert_includes adapter.calls, :cleanup
        assert_includes adapter.calls, :verify_cleanup
        assert_equal Digest::SHA256.hexdigest(bytes), identity.fetch("host_result_sha256")
        refute_equal "PASS", JSON.parse(bytes).fetch("status")
      end
    end
  end

  private

  def package(destination)
    Package.new(
      manifest: { "evidence" => { "destination" => destination } },
      candidate_sha256: "a" * 64,
      manifest_sha256: "b" * 64
    )
  end

  def orchestrate(gate_package, adapter, authorization)
    AfterFour::GateC2::HostOrchestrator.new(
      package: gate_package,
      authorization: authorization,
      adapter: adapter
    ).run
  end
end
