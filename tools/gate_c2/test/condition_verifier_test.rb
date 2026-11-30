# frozen_string_literal: true

require_relative "test_helper"

class ConditionVerifierTest < Minitest::Test
  def results
    AfterFour::GateC2::ConditionVerifier::IDS.to_h do |id|
      [id, { "status" => "PASS", "evidence" => { "synthetic_test_only" => id } }]
    end
  end

  def test_requires_all_fifteen_passes_with_nonempty_evidence
    assert_equal "PASS", AfterFour::GateC2::ConditionVerifier.new.verify!(results).fetch("status")
    assert_gate_failure("CONDITION_RESULT_SET_INVALID") do
      AfterFour::GateC2::ConditionVerifier.new.verify!(results.except("C15"))
    end
    assert_gate_failure("CONDITION_FAILED") do
      failure = { "status" => "FAIL", "evidence" => { "synthetic_test_only" => true } }
      AfterFour::GateC2::ConditionVerifier.new.verify!(results.merge("C14" => failure))
    end
    assert_gate_failure("CONDITION_EVIDENCE_MISSING") do
      missing = { "status" => "PASS", "evidence" => {} }
      AfterFour::GateC2::ConditionVerifier.new.verify!(results.merge("C14" => missing))
    end
  end
end
