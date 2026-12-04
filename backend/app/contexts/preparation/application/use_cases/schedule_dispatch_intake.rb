module Preparation
  module Application
    module UseCases
      class ScheduleDispatchIntake
        WorkItem = Data.define(:outbox_event_id, :attempt_id, :lease_token)

        def initialize(
          attempt_repository:, policy:, token_source:, worker_identity:, failure_reference_source:,
          clock:
        )
          @attempt_repository = attempt_repository
          @policy = policy
          @token_source = token_source
          @worker_identity = worker_identity
          @failure_reference_source = failure_reference_source
          @clock = clock
        end

        def call(limit:)
          bounded_limit = begin
            Integer(limit)
          rescue ArgumentError, TypeError
            raise ArgumentError, "Preparation intake batch size is invalid"
          end
          raise ArgumentError, "Preparation intake batch size is invalid" unless (1..100).cover?(bounded_limit)

          now = clock.call
          attempt_repository.list_due(limit: bounded_limit, now: now).filter_map do |candidate|
            decide(candidate, now)
          end.freeze
        end

        private

        attr_reader :attempt_repository, :policy, :token_source, :worker_identity,
          :failure_reference_source, :clock

        def decide(candidate, now)
          decision = policy.decision(candidate, now: now)
          return if decision.action == :skip
          if decision.action == :quarantine
            quarantine(candidate, decision.reason_code, now)
            return
          end

          token = token_source.call
          attempt = attempt_repository.claim(
            outbox_event_id: candidate.outbox_event_id,
            system_invocation_id: candidate.outbox_event_id,
            lease_token: token,
            lease_owner: worker_identity,
            lease_expires_at: policy.lease_expires_at(now: now),
            maximum_attempts: DispatchRecoveryPolicy::MAXIMUM_ATTEMPTS,
            now: now
          )
          return unless attempt

          WorkItem.new(
            outbox_event_id: candidate.outbox_event_id,
            attempt_id: attempt.id,
            lease_token: token
          ).freeze
        rescue Ports::DispatchAttemptRepository::InvalidCandidate => error
          quarantine(candidate, error.code, now)
          nil
        end

        def quarantine(candidate, reason_code, now)
          attempt_repository.quarantine(
            outbox_event_id: candidate.outbox_event_id,
            reason_code: reason_code || "terminal_dispatch_failure",
            failure_reference: failure_reference_source.call,
            system_invocation_id: candidate.outbox_event_id,
            now: now
          )
        end
      end
    end
  end
end
