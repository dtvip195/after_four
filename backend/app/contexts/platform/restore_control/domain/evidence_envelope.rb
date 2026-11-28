require "digest"
require "json"

module Platform
  module RestoreControl
    module Domain
      class EvidenceEnvelope
        IDENTIFIER = /\A[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*\z/
        EVIDENCE_ID = /\A[A-Za-z0-9][A-Za-z0-9._:\/-]*\z/
        REQUIREMENTS = %w[required optional rejected].freeze

        attr_reader :evidence_id, :evidence_type, :attempt_id, :invocation_id, :target_generation,
          :producer_identity, :collected_at, :content_digest, :provenance_signature,
          :requirement, :verification_result, :validation_outcome, :tool_metadata

        def self.build(content:, authenticator:, **attributes)
          digest = Digest::SHA256.hexdigest(content)
          candidate = new(**attributes, content_digest: digest, verification_result: "pending")
          result = authenticator.verify?(**candidate.provenance_attributes, content:) ? "verified" : "failed_provenance"
          new(**attributes, content_digest: digest, verification_result: result)
        end

        def initialize(evidence_id:, evidence_type:, attempt_id:, invocation_id:, target_generation:,
          producer_identity:, collected_at:, content_digest:, provenance_signature:, requirement:,
          verification_result:, validation_outcome:, tool_metadata:)
          validate_identifier(evidence_id, EVIDENCE_ID, 160, "evidence_id")
          validate_identifier(evidence_type, IDENTIFIER, 120, "evidence_type")
          RestoreAttempt::UUID.match?(attempt_id) || raise(ArgumentError, "invalid attempt_id")
          RestoreAttempt::UUID.match?(invocation_id) || raise(ArgumentError, "invalid invocation_id")
          RestoreAttempt::UUID.match?(target_generation) || raise(ArgumentError, "invalid target_generation")
          validate_identifier(producer_identity, IDENTIFIER, 160, "producer_identity")
          raise ArgumentError, "invalid collected_at" unless collected_at.is_a?(Time) && collected_at.to_f.finite?
          raise ArgumentError, "invalid digest" unless content_digest.match?(/\A[0-9a-f]{64}\z/)
          raise ArgumentError, "invalid provenance signature" unless provenance_signature.match?(/\A[0-9a-f]{64}\z/)
          raise ArgumentError, "invalid requirement" unless REQUIREMENTS.include?(requirement)
          raise ArgumentError, "invalid validation_outcome" unless %w[passed failed].include?(validation_outcome)
          unless %w[pending verified failed_provenance].include?(verification_result)
            raise ArgumentError, "invalid verification_result"
          end
          validate_metadata(tool_metadata)

          @evidence_id = evidence_id.dup.freeze
          @evidence_type = evidence_type.dup.freeze
          @attempt_id = attempt_id.dup.freeze
          @invocation_id = invocation_id.dup.freeze
          @target_generation = target_generation.dup.freeze
          @producer_identity = producer_identity.dup.freeze
          @collected_at = collected_at.dup.freeze
          @content_digest = content_digest.dup.freeze
          @provenance_signature = provenance_signature.dup.freeze
          @requirement = requirement.dup.freeze
          @verification_result = verification_result.dup.freeze
          @validation_outcome = validation_outcome.dup.freeze
          @tool_metadata = tool_metadata.transform_keys(&:dup).transform_values(&:dup).freeze
          freeze
        end

        def provenance_attributes
          {
            evidence_id:, evidence_type:, attempt_id:, invocation_id:, target_generation:,
            producer_identity:, collected_at:, content_digest:, provenance_signature:,
            requirement:, validation_outcome:, tool_metadata:
          }
        end

        private

        def validate_identifier(value, pattern, maximum, name)
          valid = value.is_a?(String) && value.length <= maximum && value.match?(pattern)
          raise ArgumentError, "invalid #{name}" unless valid
        end

        def validate_metadata(value)
          valid = value.instance_of?(Hash) && value.all? do |key, item|
            key.is_a?(String) && key.match?(IDENTIFIER) && item.is_a?(String) && item.bytesize <= 500
          end
          raise ArgumentError, "invalid tool_metadata" unless valid
        end
      end
    end
  end
end
