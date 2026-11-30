# frozen_string_literal: true

module AfterFour
  module GateC2
    class DecisionValidator
      STATUS = "GATE_C2_EXECUTION_AUTHORIZED"
      KEYS = %w[status decision_id attestation_token candidate_sha256 execution_manifest_sha256].freeze
      SHA256 = /\A[0-9a-f]{64}\z/

      def initialize(decision_id:, attestation_token:, candidate_sha256:, execution_manifest_sha256:)
        @expected = {
          "status" => STATUS,
          "decision_id" => decision_id,
          "attestation_token" => attestation_token,
          "candidate_sha256" => candidate_sha256,
          "execution_manifest_sha256" => execution_manifest_sha256
        }.freeze
        validate_expected!
      end

      def validate!(bytes:, sha256:)
        reject!("DECISION_SHA256_INVALID") unless sha256.is_a?(String) && sha256.match?(SHA256)
        reject!("DECISION_HASH_MISMATCH") unless Digest::SHA256.hexdigest(bytes) == sha256
        decision = JSON.parse(bytes)
        reject!("DECISION_OBJECT_INVALID") unless decision.is_a?(Hash)
        reject!("DECISION_KEYS_INVALID") unless decision.keys.sort == KEYS.sort
        reject!("DECISION_FIELD_TYPE_INVALID") unless decision.values.all?(String)
        reject!("DECISION_CANONICAL_JSON_INVALID") unless decision.keys == KEYS
        reject!("DECISION_CANONICAL_JSON_INVALID") unless bytes == JSON.generate(decision) + "\n"
        reject!("DECISION_STATUS_INVALID") unless decision.fetch("status") == @expected.fetch("status")
        reject!("DECISION_ID_INVALID") unless decision.fetch("decision_id") == @expected.fetch("decision_id")
        reject!("DECISION_TOKEN_INVALID") unless decision.fetch("attestation_token") == @expected.fetch("attestation_token")
        reject!("DECISION_CANDIDATE_STALE") unless decision.fetch("candidate_sha256") == @expected.fetch("candidate_sha256")
        reject!("DECISION_MANIFEST_STALE") unless decision.fetch("execution_manifest_sha256") == @expected.fetch("execution_manifest_sha256")
        true
      rescue JSON::ParserError, EncodingError
        reject!("DECISION_JSON_INVALID")
      end

      private

      def validate_expected!
        reject!("DECISION_EXPECTATION_INVALID") unless @expected.values.all?(String)
        reject!("DECISION_EXPECTATION_INVALID") unless @expected.fetch("candidate_sha256").match?(SHA256)
        reject!("DECISION_EXPECTATION_INVALID") unless @expected.fetch("execution_manifest_sha256").match?(SHA256)
      end

      def reject!(code)
        raise Failure.new(code, "Gate C2 decision rejected", 10)
      end
    end
  end
end
