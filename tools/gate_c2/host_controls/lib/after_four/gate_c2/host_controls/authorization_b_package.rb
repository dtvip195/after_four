# frozen_string_literal: true

module AfterFour
  module GateC2
    module HostControls
      module AuthorizationBPackage
        REQUIRED_REQUEST_KEYS = %w[
          request_id source_commit source_manifest_sha256 build_context_sha256 approved_exceptions
        ].freeze
        module_function

        def prepare(build_request_bytes:, expected_build_request_sha256:)
          actual_sha256 = Digest::SHA256.hexdigest(build_request_bytes)
          raise Failure, "BUILD_REQUEST_HASH_MISMATCH" unless actual_sha256 == expected_build_request_sha256
          request = JSON.parse(build_request_bytes)
          validate_request!(request)
          decision = {
            "status" => "GATE_C2_SUCCESSOR_BUILD_AUTHORIZED",
            "request_id" => request.fetch("request_id"),
            "build_request_sha256" => actual_sha256,
            "source_commit" => request.fetch("source_commit"),
            "source_manifest_sha256" => request.fetch("source_manifest_sha256"),
            "build_context_sha256" => request.fetch("build_context_sha256")
          }
          decision_bytes = JSON.generate(decision) + "\n"
          {
            "schema_version" => "after-four-gate-c2-authorization-b-review-package-v1",
            "status" => "PENDING_OWNER_COORDINATOR_DECISION",
            "authority" => "NOT_AUTHORIZED",
            "build_request_sha256" => actual_sha256,
            "proposed_decision_bytes" => decision_bytes,
            "proposed_decision_sha256" => Digest::SHA256.hexdigest(decision_bytes),
            "approved_exceptions" => request.fetch("approved_exceptions"),
            "scope_boundary" => "Authorization B does not authorize Gate C2 execution"
          }
        rescue JSON::ParserError, KeyError
          raise Failure, "BUILD_REQUEST_SCHEMA_INVALID"
        end

        def validate_request!(request)
          valid = request.is_a?(Hash) && REQUIRED_REQUEST_KEYS.all? { |key| request.key?(key) }
          valid &&= request.fetch("request_id", nil).is_a?(String) && request.fetch("request_id").match?(/\A[A-Z0-9-]+\z/)
          valid &&= request.fetch("source_commit", nil).is_a?(String) && request.fetch("source_commit").match?(/\A[0-9a-f]{40}\z/)
          valid &&= %w[source_manifest_sha256 build_context_sha256].all? do |key|
            request.fetch(key, nil).is_a?(String) && request.fetch(key).match?(/\A[0-9a-f]{64}\z/)
          end
          exceptions = request.fetch("approved_exceptions", nil)
          valid &&= exceptions.is_a?(Array) && exceptions.all? { |value| value.is_a?(String) && !value.empty? }
          raise Failure, "BUILD_REQUEST_SCHEMA_INVALID" unless valid
        end
      end
    end
  end
end
