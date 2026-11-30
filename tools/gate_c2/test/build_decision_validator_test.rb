# frozen_string_literal: true

require_relative "test_helper"

class BuildDecisionValidatorTest < Minitest::Test
  def validator
    AfterFour::GateC2::BuildDecisionValidator.new(
      request_id: "SYNTHETIC-TEST-BUILD-1",
      build_request_sha256: "a" * 64,
      source_commit: "b" * 40,
      source_manifest_sha256: "c" * 64,
      build_context_sha256: "d" * 64
    )
  end

  def decision
    {
      "status" => "GATE_C2_SUCCESSOR_BUILD_AUTHORIZED",
      "request_id" => "SYNTHETIC-TEST-BUILD-1",
      "build_request_sha256" => "a" * 64,
      "source_commit" => "b" * 40,
      "source_manifest_sha256" => "c" * 64,
      "build_context_sha256" => "d" * 64
    }
  end

  def test_accepts_only_exact_canonical_owner_authored_build_decision
    bytes = canonical_json(decision)
    assert validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
  end

  def test_rejects_extra_reordered_stale_or_pretty_json
    extra = decision.merge("extra" => true)
    assert_gate_failure("BUILD_DECISION_KEYS_INVALID") do
      bytes = canonical_json(extra)
      validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
    end

    reordered = decision.to_a.reverse.to_h
    assert_gate_failure("BUILD_DECISION_KEYS_INVALID") do
      bytes = canonical_json(reordered)
      validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
    end

    stale = decision.merge("build_context_sha256" => "e" * 64)
    assert_gate_failure("BUILD_DECISION_BINDING_MISMATCH") do
      bytes = canonical_json(stale)
      validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
    end

    pretty = JSON.pretty_generate(decision) + "\n"
    assert_gate_failure("BUILD_DECISION_CANONICAL_JSON_INVALID") do
      validator.validate!(bytes: pretty, sha256: Digest::SHA256.hexdigest(pretty))
    end
  end

  def test_rejects_missing_wrong_type_malformed_hash_and_duplicate_key_json
    missing = decision.tap { |value| value.delete("source_manifest_sha256") }
    assert_gate_failure("BUILD_DECISION_KEYS_INVALID") do
      bytes = canonical_json(missing)
      validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
    end

    wrong_type = decision.merge("request_id" => 1)
    assert_gate_failure("BUILD_DECISION_BINDING_MISMATCH") do
      bytes = canonical_json(wrong_type)
      validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
    end

    bytes = canonical_json(decision)
    assert_gate_failure("BUILD_DECISION_HASH_INVALID") do
      validator.validate!(bytes: bytes, sha256: "not-a-sha256")
    end

    duplicate = bytes.sub('"status":', '"status":"WRONG","status":')
    assert_gate_failure("BUILD_DECISION_JSON_INVALID") do
      validator.validate!(bytes: duplicate, sha256: Digest::SHA256.hexdigest(duplicate))
    end
  end
end
