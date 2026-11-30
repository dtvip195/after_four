# frozen_string_literal: true

require_relative "test_helper"

class CleanupVerifierTest < Minitest::Test
  def created
    [
      { "kind" => "network", "name" => "synthetic-net", "execution_id" => "synthetic-execution" },
      { "kind" => "volume", "name" => "synthetic-volume", "execution_id" => "synthetic-execution" }
    ]
  end

  def test_requires_every_created_resource_absent_and_preexisting_resources_preserved
    result = AfterFour::GateC2::CleanupVerifier.new.verify!(
      execution_id: "synthetic-execution",
      created_resources: created,
      cleanup_results: created.map { |resource| resource.merge("status" => "REMOVED") },
      preexisting_resources: [ "keep-me" ],
      post_cleanup_resources: [ "keep-me" ]
    )

    assert_equal "PASS", result.fetch("status")
    assert_equal [], result.fetch("residuals")
  end

  def test_rejects_residuals_missing_results_and_preexisting_removal
    assert_gate_failure("CLEANUP_RESIDUAL_RESOURCE") do
      AfterFour::GateC2::CleanupVerifier.new.verify!(
        execution_id: "synthetic-execution",
        created_resources: created,
        cleanup_results: created.map { |resource| resource.merge("status" => "REMOVED") },
        preexisting_resources: [ "keep-me" ],
        post_cleanup_resources: [ "keep-me", "synthetic-volume" ]
      )
    end

    assert_gate_failure("CLEANUP_RESULT_SET_INVALID") do
      AfterFour::GateC2::CleanupVerifier.new.verify!(
        execution_id: "synthetic-execution",
        created_resources: created,
        cleanup_results: [],
        preexisting_resources: [ "keep-me" ],
        post_cleanup_resources: [ "keep-me" ]
      )
    end

    assert_gate_failure("CLEANUP_PREEXISTING_RESOURCE_MISSING") do
      AfterFour::GateC2::CleanupVerifier.new.verify!(
        execution_id: "synthetic-execution",
        created_resources: created,
        cleanup_results: created.map { |resource| resource.merge("status" => "REMOVED") },
        preexisting_resources: [ "keep-me" ],
        post_cleanup_resources: []
      )
    end
  end
end
