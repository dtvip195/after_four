module Preparation
  module Application
    module UseCases
      class ReportHandoffIssue
        Result = Data.define(:snapshot, :replayed)

        def initialize(repository:, clock:)
          @repository = repository
          @clock = clock
        end

        def call(
          organization_id:, branch_id:, handoff_id:, actor_id:, reason:, idempotency_key:
        )
          key = idempotency_key.to_s
          raise ArgumentError, "Idempotency key is invalid" unless key.length.between?(16, 200)
          normalized_reason = normalize_reason(reason)
          existing = repository.find_event(
            branch_id: branch_id, event_type: "issue_reported", idempotency_key: key
          )
          if existing
            return replay(
              existing, organization_id, branch_id, handoff_id, actor_id, normalized_reason
            )
          end

          snapshot = repository.report_issue(
            organization_id: organization_id,
            branch_id: branch_id,
            handoff_id: handoff_id,
            actor_id: actor_id,
            reason: normalized_reason,
            idempotency_key: key,
            occurred_at: clock.call
          )
          Result.new(snapshot: snapshot, replayed: false)
        rescue Ports::HandoffRepository::DuplicateRequest
          existing = repository.find_event(
            branch_id: branch_id, event_type: "issue_reported", idempotency_key: key
          )
          replay(existing, organization_id, branch_id, handoff_id, actor_id, normalized_reason)
        end

        private

        attr_reader :repository, :clock

        def replay(event, organization_id, branch_id, handoff_id, actor_id, reason)
          snapshot = event && repository.list(organization_id: organization_id, branch_id: branch_id)
            .find { |candidate| candidate.id == event.handoff_id }
          unless snapshot && snapshot.id == handoff_id && event.actor_id == actor_id &&
              event.reason == reason
            raise ArgumentError, "Handoff issue key has different input"
          end

          Result.new(snapshot: snapshot, replayed: true)
        end

        def normalize_reason(reason)
          value = reason.to_s.strip.gsub(/\s+/, " ")
          raise ArgumentError, "Issue reason is required" unless value.length.between?(1, 500)

          value
        end
      end
    end
  end
end
