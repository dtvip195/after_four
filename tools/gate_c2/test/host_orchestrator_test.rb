# frozen_string_literal: true

require_relative "test_helper"

class HostOrchestratorTest < Minitest::Test
  class RecordingAdapter
    attr_reader :calls

    def initialize(runner_status: "PASS", transfer_status: "PASS", cleanup_residuals: [], create_failure: false, interrupt: false)
      @runner_status = runner_status
      @transfer_status = transfer_status
      @cleanup_residuals = cleanup_residuals
      @create_failure = create_failure
      @interrupt = interrupt
      @calls = []
      @created_resources = []
      @condition_results = AfterFour::GateC2::ConditionVerifier::IDS.to_h do |id|
        [id, { "status" => "PASS", "evidence" => { "synthetic_test_only" => id } }]
      end
    end

    def preflight(_package) = record(:preflight, { "status" => "PASS" })
    def verify_images(_package) = record(:verify_images, { "status" => "PASS" })
    attr_reader :created_resources, :condition_results

    def create_resources(_package)
      calls << :create_resources
      created_resources << "synthetic-network"
      raise AfterFour::GateC2::Failure.new("CREATE_FAILED", "synthetic", 40) if @create_failure

      created_resources.concat(%w[synthetic-volume synthetic-container])
    end
    def bootstrap_databases(_package) = record(:bootstrap_databases, { "status" => "PASS" })
    def run_runner(_package)
      calls << :run_runner
      raise Interrupt if @interrupt

      { "status" => @runner_status }
    end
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

    assert_equal "EVIDENCE_READY_FOR_INDEPENDENT_REVIEW", result.status
    assert_equal %i[preflight verify_images create_resources bootstrap_databases run_runner transfer_evidence cleanup verify_cleanup], adapter.calls
    assert_equal "PASS", result.evidence.fetch("condition_verification").fetch("status")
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

  def test_partial_resource_creation_is_cleaned_up
    adapter = RecordingAdapter.new(create_failure: true)

    result = AfterFour::GateC2::HostOrchestrator.new(
      package: Package.new(identity: "synthetic"), authorization: valid_validator, adapter: adapter
    ).run

    assert_equal "FAIL", result.status
    assert_includes adapter.calls, :cleanup
    assert_includes adapter.calls, :verify_cleanup
  end

  def test_interruption_is_classified_and_cleanup_is_verified
    adapter = RecordingAdapter.new(interrupt: true)

    result = AfterFour::GateC2::HostOrchestrator.new(
      package: Package.new(identity: "synthetic"), authorization: valid_validator, adapter: adapter
    ).run

    assert_equal "FAIL", result.status
    assert_equal "HOST_INTERRUPTED", result.failure_code
    assert_includes adapter.calls, :cleanup
    assert_includes adapter.calls, :verify_cleanup
  end

  def test_missing_condition_evidence_prevents_pass
    adapter = RecordingAdapter.new
    adapter.condition_results.delete("C14")

    result = AfterFour::GateC2::HostOrchestrator.new(
      package: Package.new(identity: "synthetic"), authorization: valid_validator, adapter: adapter
    ).run

    assert_equal "FAIL", result.status
    assert_equal "CONDITION_RESULT_SET_INVALID", result.failure_code
  end
end
