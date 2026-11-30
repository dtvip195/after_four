# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "pathname"
require "tmpdir"

$LOAD_PATH.unshift(Pathname(__dir__).join("../lib").expand_path.to_s)
require "after_four/gate_c2"

module GateC2TestSupport
  SYNTHETIC_SHA = "a" * 64
  SYNTHETIC_CANDIDATE_SHA = "b" * 64
  SYNTHETIC_MANIFEST_SHA = "c" * 64
  SYNTHETIC_DECISION_ID = "SYNTHETIC-TEST-ONLY-GATE-C2-DECISION"
  SYNTHETIC_TOKEN = "SYNTHETIC_TEST_ONLY_NOT_AUTHORIZATION"

  def canonical_json(value)
    JSON.generate(value) + "\n"
  end

  def decision(overrides = {})
    {
      "status" => "GATE_C2_EXECUTION_AUTHORIZED",
      "decision_id" => SYNTHETIC_DECISION_ID,
      "attestation_token" => SYNTHETIC_TOKEN,
      "candidate_sha256" => SYNTHETIC_CANDIDATE_SHA,
      "execution_manifest_sha256" => SYNTHETIC_MANIFEST_SHA
    }.merge(overrides)
  end

  def assert_gate_failure(code)
    error = assert_raises(AfterFour::GateC2::Failure) { yield }
    assert_equal code, error.code
  end
end

class Minitest::Test
  include GateC2TestSupport
end
