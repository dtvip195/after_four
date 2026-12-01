module Platform
  module RestoreControl
    module Application
      class UnifiedOrchestrator
        def initialize(control_plane:, authenticator:, restore_tools:, exposure_gate: nil,
          clock: -> { Time.now.utc }, failure_injector: nil)
          @control_plane = control_plane
          @authenticator = authenticator
          @restore_tools = restore_tools.freeze
          @exposure_gate = exposure_gate
          @clock = clock
          @failure_injector = failure_injector
        end

        def execute(**request)
          @control_plane.synchronize_attempt(attempt_id: request.fetch(:attempt_id)) do
            execute_synchronized(request)
          end
        end

        private

        def execute_synchronized(request)
          if request.key?(:source_digest) || request.key?(:restore_plan)
            raise ArgumentError, "restore source and target evidence must be computed by the restore adapter"
          end
          existing = @control_plane.attempt(attempt_id: request.fetch(:attempt_id))
          restore_plan = if existing
            RestorePlan.new(
              source_artifact: existing.source_artifact,
              target_attestation: existing.target_attestation
            )
          else
            @restore_tools.fetch(request.fetch(:restore_class)).plan(context: request)
          end
          raise ControlFailure, "restore adapter returned an invalid plan" unless restore_plan.is_a?(RestorePlan)
          request = request.merge(restore_plan:)
          if existing
            attempt = @control_plane.start_attempt(**request, fencing_token: existing.fencing_token)
            return resume(attempt, existing.fencing_token, request)
          end

          token = @control_plane.create_generation(
            target_identity: request.fetch(:target_identity),
            target_generation: request.fetch(:target_generation),
            producer_identity: request.fetch(:producer_identity),
            target_attestation: restore_plan.target_attestation
          )
          attempt = @control_plane.start_attempt(**request, fencing_token: token)
          return resume(attempt, token, request) unless attempt.state == :started

          run_fresh_attempt(attempt, token, request)
        end

        def run_fresh_attempt(attempt, token, request)
          @control_plane.begin_restore(attempt_id: attempt.attempt_id)
          invocation = @restore_tools.fetch(request.fetch(:restore_class)).invoke(
            context: request.merge(fencing_token: token)
          )
          @failure_injector&.call(:after_restore_before_evidence)
          unless invocation.success?
            persist_evidence(invocation, request)
            @control_plane.reject(attempt_id: attempt.attempt_id, reason: "restore process exited unsuccessfully")
            return result(:rejected, attempt, token, replay: false)
          end

          @control_plane.begin_validation(attempt_id: attempt.attempt_id)
          persist_evidence(invocation, request)
          @failure_injector&.call(:after_evidence_before_completion)
          complete_and_promote(attempt, token, request, replay: false)
        rescue Infrastructure::EvidenceCollectionFailure => error
          persist_evidence(error.partial_result, request) if error.partial_result
          @control_plane.reject(attempt_id: attempt.attempt_id, reason: "restore evidence collection failed")
          raise
        rescue Infrastructure::RestoreToolFailure
          @control_plane.reject(attempt_id: attempt.attempt_id, reason: "restore tool failed before authoritative evidence")
          raise
        end

        def resume(attempt, token, request)
          case attempt.state
          when :accepted, :rejected
            result(attempt.state, attempt, token, replay: true)
          when :restoring
            @control_plane.reject(
              attempt_id: attempt.attempt_id,
              reason: "interrupted invocation has no complete persisted evidence"
            )
            result(:rejected, attempt, token, replay: true)
          when :validating
            complete_and_promote(attempt, token, request, replay: true)
          when :completed
            promote(attempt, token, request, replay: true)
          else
            raise ControlFailure, "restore attempt cannot be resumed from #{attempt.state}"
          end
        rescue IncompleteEvidence
          @control_plane.reject(attempt_id: attempt.attempt_id, reason: "interrupted evidence set is incomplete")
          result(:rejected, attempt, token, replay: true)
        end

        def complete_and_promote(attempt, token, request, replay:)
          @control_plane.complete(attempt_id: attempt.attempt_id)
          @failure_injector&.call(:after_completion_before_promotion)
          promote(attempt, token, request, replay:)
        end

        def promote(attempt, token, request, replay:)
          injector = @failure_injector && -> { @failure_injector.call(:inside_promotion) }
          @control_plane.promote(
            attempt_id: attempt.attempt_id,
            target_generation: request.fetch(:target_generation),
            fencing_token: token,
            failure_injector: injector
          )
          result(:accepted, attempt, token, replay:)
        end

        def persist_evidence(invocation, request)
          invocation.evidence.each do |type, entry|
            attributes = {
              evidence_id: "#{type}-#{request.fetch(:evidence_manifest_id)}",
              evidence_type: type,
              attempt_id: request.fetch(:attempt_id),
              invocation_id: request.fetch(:invocation_id),
              target_generation: request.fetch(:target_generation),
              producer_identity: request.fetch(:producer_identity),
              collected_at: @clock.call,
              requirement: "required",
              validation_outcome: entry.validation_outcome,
              tool_metadata: entry.tool_metadata.merge(
                "process_identity" => invocation.process_identity,
                "exit_status" => invocation.exit_status.to_s,
                "restore_plan_fingerprint" => request.fetch(:restore_plan).fingerprint
              )
            }
            signature = @authenticator.sign(**attributes, content_digest: entry.content_digest, content: entry.content)
            @control_plane.record_evidence(
              **attributes, content: entry.content, provenance_signature: signature
            )
          end
        end

        def result(status, attempt, token, replay:)
          exposure = exposure_result(status, attempt)
          OrchestrationResult.new(
            status:, attempt_id: attempt.attempt_id,
            target_generation: attempt.target_generation, fencing_token: token, replay:,
            exposure_status: exposure.state, exposure_reference: exposure.reference
          )
        end

        def exposure_result(status, attempt)
          return Contracts::ExposureResult.new(state: :withheld, reference: "restore-not-accepted") unless status == :accepted
          return Contracts::ExposureResult.new(
            state: :withheld,
            reference: "deployment-exposure-gate-not-configured"
          ) unless @exposure_gate

          accepted = @control_plane.accepted_generation(
            target_identity: attempt.target_identity,
            target_generation: attempt.target_generation
          )
          raise ControlFailure, "accepted generation could not be reloaded for exposure" unless accepted

          result = @exposure_gate.reconcile(accepted_generation: accepted)
          unless result.is_a?(Contracts::ExposureResult)
            raise ControlFailure, "exposure gate returned an invalid result"
          end

          result
        end
      end
    end
  end
end
