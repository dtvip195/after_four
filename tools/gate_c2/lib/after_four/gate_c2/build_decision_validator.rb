# frozen_string_literal: true

module AfterFour
  module GateC2
    class BuildDecisionValidator
      KEYS = %w[
        status request_id build_request_sha256 source_commit source_manifest_sha256 build_context_sha256
      ].freeze
      STATUS = "GATE_C2_SUCCESSOR_BUILD_AUTHORIZED"
      SHA256 = /\A[0-9a-f]{64}\z/
      GIT_SHA = /\A[0-9a-f]{40}\z/

      def initialize(request_id:, build_request_sha256:, source_commit:, source_manifest_sha256:, build_context_sha256:)
        @expected = {
          "status" => STATUS,
          "request_id" => request_id,
          "build_request_sha256" => build_request_sha256,
          "source_commit" => source_commit,
          "source_manifest_sha256" => source_manifest_sha256,
          "build_context_sha256" => build_context_sha256
        }
        validate_expected!
      end

      def validate!(bytes:, sha256:)
        reject!("BUILD_DECISION_HASH_INVALID") unless sha256.is_a?(String) && sha256.match?(SHA256)
        reject!("BUILD_DECISION_HASH_MISMATCH") unless Digest::SHA256.hexdigest(bytes) == sha256
        value = JSON.parse(bytes)
        reject!("BUILD_DECISION_OBJECT_INVALID") unless value.is_a?(Hash)
        reject!("BUILD_DECISION_KEYS_INVALID") unless value.keys == KEYS
        reject!("BUILD_DECISION_CANONICAL_JSON_INVALID") unless bytes == JSON.generate(value) + "\n"
        reject!("BUILD_DECISION_BINDING_MISMATCH") unless value == @expected
        true
      rescue JSON::ParserError, EncodingError
        reject!("BUILD_DECISION_JSON_INVALID")
      end

      private

      def validate_expected!
        reject!("BUILD_DECISION_EXPECTATION_INVALID") unless @expected.fetch("source_commit").match?(GIT_SHA)
        hashes = @expected.values_at("build_request_sha256", "source_manifest_sha256", "build_context_sha256")
        reject!("BUILD_DECISION_EXPECTATION_INVALID") unless hashes.all? { |value| value.match?(SHA256) }
        reject!("BUILD_DECISION_EXPECTATION_INVALID") unless @expected.fetch("request_id").match?(/\A[A-Z0-9-]+\z/)
      end

      def reject!(code)
        raise Failure.new(code, "Gate C2 successor build decision rejected", 10)
      end
    end
  end
end
