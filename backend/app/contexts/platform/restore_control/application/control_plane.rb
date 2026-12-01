module Platform
  module RestoreControl
    module Application
      class ControlPlane
        def initialize(ledger:, authenticator:, clock: -> { Time.now.utc })
          @ledger = ledger
          @authenticator = authenticator
          @clock = clock
        end

        def create_generation(target_identity:, target_generation:, producer_identity:, target_attestation:)
          @ledger.create_generation(
            target_identity:, target_generation:, producer_identity:, target_attestation:, created_at: @clock.call
          )
        end

        def start_attempt(**attributes)
          @ledger.start_attempt(**attributes, started_at: @clock.call)
        end

        def synchronize_attempt(attempt_id:, &block)
          @ledger.synchronize_attempt(attempt_id:, &block)
        end

        def begin_restore(attempt_id:)
          @ledger.transition(attempt_id:, operation: :begin_restore, at: @clock.call)
        end

        def begin_validation(attempt_id:)
          @ledger.transition(attempt_id:, operation: :begin_validation, at: @clock.call)
        end

        def record_evidence(content:, provenance_signature:, **attributes)
          envelope = Domain::EvidenceEnvelope.build(
            **attributes, content:, provenance_signature:, authenticator: @authenticator
          )
          @ledger.record_evidence(envelope)
          if envelope.verification_result != "verified"
            raise Domain::UnverifiedProvenance, "evidence producer provenance could not be verified"
          end

          envelope
        end

        def complete(attempt_id:)
          @ledger.complete(attempt_id:, at: @clock.call)
        end

        def reject(attempt_id:, reason:)
          @ledger.transition(attempt_id:, operation: :reject, at: @clock.call, reason:)
        end

        def promote(attempt_id:, target_generation:, fencing_token:, failure_injector: nil)
          @ledger.promote(
            attempt_id:, target_generation:, fencing_token:, at: @clock.call, failure_injector:
          )
        end

        def accepted_generation(target_identity:, target_generation:)
          @ledger.accepted_generation(target_identity:, target_generation:)
        end

        def evidence_manifest(attempt_id:)
          @ledger.evidence_manifest(attempt_id:)
        end

        def attempt(attempt_id:)
          @ledger.attempt(attempt_id:)
        end
      end
    end
  end
end
