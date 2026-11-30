# frozen_string_literal: true

require_relative "test_helper"

class DecisionValidatorTest < Minitest::Test
  def validator
    AfterFour::GateC2::DecisionValidator.new(
      decision_id: SYNTHETIC_DECISION_ID,
      attestation_token: SYNTHETIC_TOKEN,
      candidate_sha256: SYNTHETIC_CANDIDATE_SHA,
      execution_manifest_sha256: SYNTHETIC_MANIFEST_SHA
    )
  end

  def test_accepts_only_the_exact_canonical_five_field_decision
    bytes = canonical_json(decision)

    assert validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
  end

  def test_rejects_additional_missing_reordered_or_whitespace_ambiguous_json
    assert_gate_failure("DECISION_KEYS_INVALID") do
      bytes = canonical_json(decision("extra" => true))
      validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
    end

    missing = decision.tap { |value| value.delete("attestation_token") }
    assert_gate_failure("DECISION_KEYS_INVALID") do
      bytes = canonical_json(missing)
      validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
    end

    reordered = decision.to_a.reverse.to_h
    assert_gate_failure("DECISION_CANONICAL_JSON_INVALID") do
      bytes = canonical_json(reordered)
      validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
    end

    assert_gate_failure("DECISION_CANONICAL_JSON_INVALID") do
      bytes = JSON.pretty_generate(decision) + "\n"
      validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
    end
  end

  def test_rejects_wrong_types_hashes_status_token_and_bindings
    {
      "DECISION_STATUS_INVALID" => { "status" => "PREPARED" },
      "DECISION_ID_INVALID" => { "decision_id" => "WRONG" },
      "DECISION_TOKEN_INVALID" => { "attestation_token" => "WRONG" },
      "DECISION_CANDIDATE_STALE" => { "candidate_sha256" => "d" * 64 },
      "DECISION_MANIFEST_STALE" => { "execution_manifest_sha256" => "e" * 64 },
      "DECISION_FIELD_TYPE_INVALID" => { "attestation_token" => 1 }
    }.each do |code, override|
      assert_gate_failure(code) do
        bytes = canonical_json(decision(override))
        validator.validate!(bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes))
      end
    end

    assert_gate_failure("DECISION_SHA256_INVALID") do
      bytes = canonical_json(decision)
      validator.validate!(bytes: bytes, sha256: "not-a-hash")
    end
  end

  def test_rejects_hash_mismatch_and_duplicate_keys
    bytes = canonical_json(decision)
    assert_gate_failure("DECISION_HASH_MISMATCH") do
      validator.validate!(bytes: bytes, sha256: "f" * 64)
    end

    duplicate = bytes.sub('"status":', '"status":"WRONG","status":')
    assert_gate_failure("DECISION_JSON_INVALID") do
      validator.validate!(bytes: duplicate, sha256: Digest::SHA256.hexdigest(duplicate))
    end
  end
end
