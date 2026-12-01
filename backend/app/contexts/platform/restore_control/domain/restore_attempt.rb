module Platform
  module RestoreControl
    module Domain
      class RestoreAttempt
        UUID = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/
        MACHINE_IDENTIFIER = /\A[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*\z/
        RESTORE_CLASSES = %w[structure_sql logical_existing logical_create physical].freeze
        TRANSITIONS = {
          started: { begin_restore: :restoring, reject: :rejected },
          restoring: { begin_validation: :validating, reject: :rejected },
          validating: { complete: :completed, reject: :rejected },
          completed: { reject: :rejected },
          rejected: {},
          accepted: {}
        }.freeze

        attr_reader :attempt_id, :invocation_id, :target_identity, :target_generation,
          :fencing_token, :restore_class, :producer_identity, :source_digest,
          :source_artifact, :target_attestation, :evidence_manifest_id, :state, :started_at,
          :completed_at, :failure_reason

        def self.start(**attributes)
          new(**attributes, state: :started, completed_at: nil, failure_reason: nil)
        end

        def begin_restore(at:)
          transition(:begin_restore, at:)
        end

        def begin_validation(at:)
          transition(:begin_validation, at:)
        end

        def complete(at:)
          transition(:complete, at:)
        end

        def reject(at:, reason:)
          transition(:reject, at:, reason:)
        end

        def initialize(attempt_id:, invocation_id:, target_identity:, target_generation:, fencing_token:,
          restore_class:, producer_identity:, source_artifact:, target_attestation:, evidence_manifest_id:,
          state:, started_at:, completed_at:, failure_reason:)
          validate_uuid(attempt_id, "attempt_id")
          validate_uuid(invocation_id, "invocation_id")
          validate_uuid(target_generation, "target_generation")
          validate_uuid(evidence_manifest_id, "evidence_manifest_id")
          validate_machine(target_identity, "target_identity")
          validate_machine(producer_identity, "producer_identity")
          raise ArgumentError, "invalid fencing_token" unless fencing_token.is_a?(Integer) && fencing_token.positive?
          raise ArgumentError, "invalid restore_class" unless RESTORE_CLASSES.include?(restore_class)
          unless source_artifact.is_a?(SourceArtifactDescriptor) &&
              target_attestation.is_a?(TargetGenerationAttestation)
            raise ArgumentError, "invalid restore source or target attestation"
          end
          unless target_attestation.target_identity == target_identity &&
              target_attestation.target_generation == target_generation
            raise ArgumentError, "restore plan target binding does not match the attempt"
          end
          raise ArgumentError, "invalid state" unless TRANSITIONS.key?(state)
          raise ArgumentError, "invalid started_at" unless started_at.is_a?(Time) && started_at.to_f.finite?

          @attempt_id = attempt_id.dup.freeze
          @invocation_id = invocation_id.dup.freeze
          @target_identity = target_identity.dup.freeze
          @target_generation = target_generation.dup.freeze
          @fencing_token = fencing_token
          @restore_class = restore_class.dup.freeze
          @producer_identity = producer_identity.dup.freeze
          @source_artifact = source_artifact
          @target_attestation = target_attestation
          @source_digest = source_artifact.content_digest
          @evidence_manifest_id = evidence_manifest_id.dup.freeze
          @state = state
          @started_at = started_at.dup.freeze
          @completed_at = completed_at&.dup&.freeze
          @failure_reason = failure_reason&.dup&.freeze
          freeze
        end

        private

        def transition(operation, at:, reason: nil)
          next_state = TRANSITIONS.fetch(state)[operation]
          raise InvalidTransition, "#{operation} is invalid from #{state}" unless next_state
          raise ArgumentError, "invalid transition time" unless at.is_a?(Time) && at.to_f.finite? && at >= started_at
          if operation == :reject && (!reason.is_a?(String) || reason.empty? || reason.length > 500)
            raise ArgumentError, "invalid failure reason"
          end

          self.class.new(
            attempt_id:, invocation_id:, target_identity:, target_generation:, fencing_token:,
            restore_class:, producer_identity:, source_artifact:, target_attestation:, evidence_manifest_id:,
            state: next_state, started_at:, completed_at: %i[complete reject].include?(operation) ? at : completed_at,
            failure_reason: operation == :reject ? reason : failure_reason
          )
        end

        def validate_uuid(value, name)
          raise ArgumentError, "invalid #{name}" unless value.is_a?(String) && value.match?(UUID)
        end

        def validate_machine(value, name)
          raise ArgumentError, "invalid #{name}" unless value.is_a?(String) && value.length <= 160 && value.match?(MACHINE_IDENTIFIER)
        end
      end
    end
  end
end
