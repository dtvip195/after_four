# frozen_string_literal: true

require_relative "test_helper"

class HostOrchestratorTest < Minitest::Test
  class RecordingAdapter
    attr_reader :calls

    def initialize(runner_status: "PASS", transfer_status: "PASS", cleanup_residuals: [])
      @runner_status = runner_status
      @transfer_status = transfer_status
      @cleanup_residuals = cleanup_residuals
      @calls = []
    end

    def preflight(_package) = record(:preflight, { "status" => "PASS" })
    def verify_images(_package) = record(:verify_images, { "status" => "PASS" })
    def create_resources(_package) = record(:create_resources, %w[synthetic-network synthetic-volume synthetic-container])
    def bootstrap_databases(_package) = record(:bootstrap_databases, { "status" => "PASS" })
    def run_runner(_package) = record(:run_runner, { "status" => @runner_status })
    def transfer_evidence(_package) = record(:transfer_evidence, { "status" => @transfer_status })
    def cleanup(resources) = record(:cleanup, { "status" => "PASS", "resources" => resources })
    def verify_cleanup(_resources) = record(:verify_cleanup, { "status" => @cleanup_residuals.empty? ? "PASS" : "FAIL", "residuals" => @cleanup_residuals })

    private

    def record(name, result)
      calls << name
      result
    end
  end

  Package = Data.define(:identity)

  def valid_validator
    Class.new do
      def validate! = true
    end.new
  end

  def test_authorization_is_validated_before_any_host_or_database_side_effect
    adapter = RecordingAdapter.new
    rejecting = Class.new do
      def validate! = raise(AfterFour::GateC2::Failure.new("DECISION_MISSING", "synthetic", 10))
    end.new

    result = AfterFour::GateC2::HostOrchestrator.new(package: Package.new(identity: "synthetic"), authorization: rejecting, adapter: adapter).run

    assert_equal "BLOCKED", result.status
    assert_empty adapter.calls
  end

  def test_success_requires_runner_transfer_and_independently_verified_cleanup
    adapter = RecordingAdapter.new

    result = AfterFour::GateC2::HostOrchestrator.new(package: Package.new(identity: "synthetic"), authorization: valid_validator, adapter: adapter).run

    assert_equal "PASS", result.status
    assert_equal %i[preflight verify_images create_resources bootstrap_databases run_runner transfer_evidence cleanup verify_cleanup], adapter.calls
  end

  def test_runner_failure_still_cleans_up_and_cannot_be_pass
    adapter = RecordingAdapter.new(runner_status: "FAIL")

    result = AfterFour::GateC2::HostOrchestrator.new(package: Package.new(identity: "synthetic"), authorization: valid_validator, adapter: adapter).run

    assert_equal "FAIL", result.status
    assert_includes adapter.calls, :cleanup
    assert_includes adapter.calls, :verify_cleanup
    refute_includes adapter.calls, :transfer_evidence
  end

  def test_transfer_or_cleanup_verification_failure_prevents_pass
    transfer = RecordingAdapter.new(transfer_status: "FAIL")
    transfer_result = AfterFour::GateC2::HostOrchestrator.new(package: Package.new(identity: "synthetic"), authorization: valid_validator, adapter: transfer).run
    assert_equal "FAIL", transfer_result.status

    cleanup = RecordingAdapter.new(cleanup_residuals: [ "synthetic-volume" ])
    cleanup_result = AfterFour::GateC2::HostOrchestrator.new(package: Package.new(identity: "synthetic"), authorization: valid_validator, adapter: cleanup).run
    assert_equal "FAIL", cleanup_result.status
    assert_equal [ "synthetic-volume" ], cleanup_result.evidence.fetch("cleanup_verification").fetch("residuals")
  end
end
