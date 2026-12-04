module Preparation
  module Application
    class DispatchRecoveryPolicy
      MAXIMUM_ATTEMPTS = 8
      LEASE_DURATION = 2 * 60
      RETRY_BACKOFF = [ 5, 15, 45, 120, 300, 600, 1_200, 1_800 ].freeze

      Decision = Data.define(:action, :reason_code)

      def decision(candidate, now:)
        unless candidate.is_a?(Ports::DispatchAttemptRepository::Candidate)
          return Decision.new(action: :quarantine, reason_code: "outbox_event_inconsistent")
        end
        return Decision.new(action: :skip, reason_code: "already_quarantined") if candidate.quarantined
        unless candidate.event_type == UseCases::AcceptDispatch::EVENT_TYPE &&
            candidate.aggregate_type == UseCases::AcceptDispatch::AGGREGATE_TYPE
          return Decision.new(action: :quarantine, reason_code: "outbox_event_inconsistent")
        end
        return Decision.new(action: :skip, reason_code: "not_due") if
          candidate.outbox_status != "pending" || candidate.available_at > now

        attempt = candidate.latest_attempt
        if attempt&.status == "started" && attempt.lease_expires_at && attempt.lease_expires_at > now
          return Decision.new(action: :skip, reason_code: "active_lease")
        end
        if attempt&.status == "failed" && attempt.failure_classification != "transient"
          return Decision.new(action: :quarantine, reason_code: attempt.error_code)
        end
        if candidate.attempt_count >= MAXIMUM_ATTEMPTS
          return Decision.new(action: :quarantine, reason_code: "retry_budget_exhausted")
        end

        Decision.new(action: :claim, reason_code: nil)
      end

      def lease_expires_at(now:)
        now + LEASE_DURATION
      end

      def retry_at(attempt_number:, now:)
        index = [ Integer(attempt_number) - 1, RETRY_BACKOFF.length - 1 ].min
        now + RETRY_BACKOFF.fetch(index)
      end
    end
  end
end
