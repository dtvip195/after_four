module Preparation
  module Application
    module Queries
      class InspectDispatchReadiness
        Result = Data.define(:items, :observed_at, :limit)

        LIMIT_RANGE = 1..100

        def initialize(reader:, order_snapshot_source:, clock:, overdue_after: 15 * 60)
          @reader = reader
          @order_snapshot_source = order_snapshot_source
          @clock = clock
          @overdue_after = overdue_after
        end

        def call(limit: 100)
          bounded_limit = Integer(limit)
          raise ArgumentError, "Preparation readiness limit is invalid" unless LIMIT_RANGE.cover?(bounded_limit)

          observed_at = clock.call
          items = reader.list(limit: bounded_limit).map do |candidate|
            classify(candidate, observed_at)
          end.freeze
          Result.new(items: items, observed_at: observed_at, limit: bounded_limit).freeze
        rescue ArgumentError, TypeError
          raise ArgumentError, "Preparation readiness limit is invalid"
        end

        private

        attr_reader :reader, :order_snapshot_source, :clock, :overdue_after

        def classify(candidate, observed_at)
          classification = retained_classification(candidate, observed_at) || source_classification(candidate)
          Contracts::DispatchRecoveryItem.new(
            dispatch_id: candidate.dispatch_id,
            order_id: candidate.order_id,
            branch_id: candidate.branch_id,
            outbox_event_id: candidate.outbox_event_id,
            ticket_id: candidate.ticket_id,
            classification: classification,
            overdue: overdue?(candidate, observed_at),
            attempt_number: candidate.attempt_number,
            error_code: candidate.error_code,
            failure_reference: candidate.failure_reference,
            requested_at: candidate.requested_at,
            available_at: candidate.available_at,
            observed_at: observed_at
          ).freeze
        end

        def retained_classification(candidate, observed_at)
          if candidate.ticket_id
            return "accepted_ticket" if candidate.dispatch_status == "dispatched" &&
              candidate.outbox_status == "published"

            return "evidence_integrity_failure"
          end
          return "evidence_integrity_failure" if candidate.dispatch_status != "pending"
          return "evidence_integrity_failure" unless candidate.outbox_status == "pending"

          case candidate.attempt_status
          when "started"
            candidate.attempt_started_at <= observed_at - overdue_after ? "stuck_processing" : "processing"
          when "failed"
            {
              "transient" => "retryable_failure",
              "unsupported" => "unsupported_source",
              "evidence_integrity" => "evidence_integrity_failure",
              "permanent" => "permanent_failure"
            }.fetch(candidate.failure_classification, "evidence_integrity_failure")
          when "succeeded"
            "evidence_integrity_failure"
          end
        end

        def source_classification(candidate)
          result = order_snapshot_source.fetch(order_id: candidate.order_id)
          return "pending_outbox" if result.found?
          return "unsupported_source" if result.unsupported?
          return "retryable_failure" if result.unavailable?

          "evidence_integrity_failure"
        end

        def overdue?(candidate, observed_at)
          return false if candidate.ticket_id

          reference = candidate.attempt_started_at || candidate.available_at || candidate.requested_at
          reference <= observed_at - overdue_after
        end
      end
    end
  end
end
