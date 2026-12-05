module Preparation
  module Application
    module UseCases
      class ScheduleDispatchIntake
        WorkItem = Data.define(:outbox_event_id, :attempt_id, :lease_token)

        def initialize(
          attempt_repository:, policy:, token_source:, worker_identity:, clock:
        )
          @attempt_repository = attempt_repository
          @policy = policy
          @token_source = token_source
          @worker_identity = worker_identity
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

        attr_reader :attempt_repository, :policy, :token_source, :worker_identity, :clock

        def decide(candidate, now)
          decision = policy.decision(candidate, now: now)
          return if decision.action == :skip
          if decision.action == :quarantine
            quarantine(candidate)
            return
          end

          token = token_source.call
          attempt = attempt_repository.claim(
            outbox_event_id: candidate.outbox_event_id,
            system_invocation_id: candidate.outbox_event_id,
            lease_token: token,
            lease_owner: worker_identity
          )
          return unless attempt

          WorkItem.new(
            outbox_event_id: candidate.outbox_event_id,
            attempt_id: attempt.id,
            lease_token: token
          ).freeze
        rescue Ports::DispatchAttemptRepository::InvalidCandidate
          quarantine(candidate)
          nil
        end

        def quarantine(candidate)
          attempt_repository.quarantine(outbox_event_id: candidate.outbox_event_id)
        end
      end
    end
  end
end
