module Preparation
  module Application
    module Queries
      class InspectDispatchReadiness
        Result = Data.define(
          :items,
          :observed_at,
          :limit,
          :inspected_count,
          :inspected_category_counts,
          :next_cursor,
          :complete
        )

        LIMIT_RANGE = 1..100

        def initialize(reader:, order_snapshot_source:, clock:, overdue_after: 15 * 60)
          @reader = reader
          @order_snapshot_source = order_snapshot_source
          @clock = clock
          @overdue_after = overdue_after
        end

        def call(limit: 100, after: nil)
          bounded_limit = Integer(limit)
          raise ArgumentError, "Preparation readiness limit is invalid" unless LIMIT_RANGE.cover?(bounded_limit)
          unless after.nil? || after.instance_of?(Contracts::DispatchRecoveryCursor)
            raise ArgumentError, "Preparation readiness cursor is invalid"
          end

          observed_at = after&.observed_at || clock.call
          page = reader.list(limit: bounded_limit, cursor: after, observed_at: observed_at)
          items = page.candidates.map do |candidate|
            classify(candidate, observed_at)
          end.freeze
          Result.new(
            items: items,
            observed_at: observed_at,
            limit: bounded_limit,
            inspected_count: items.length,
            inspected_category_counts: category_counts(items),
            next_cursor: page.next_cursor,
            complete: page.next_cursor.nil?
          ).freeze
        rescue ArgumentError, TypeError
          raise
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
            lease_owner: candidate.lease_owner,
            lease_expires_at: candidate.lease_expires_at,
            heartbeat_at: candidate.heartbeat_at,
            quarantine_reason: candidate.quarantine_reason,
            quarantined_at: candidate.quarantined_at,
            requested_at: candidate.requested_at,
            available_at: candidate.available_at,
            observed_at: observed_at
          ).freeze
        end

        def retained_classification(candidate, observed_at)
          return "quarantined" if candidate.quarantined_at

          if candidate.ticket_id
            return "accepted_ticket" if candidate.dispatch_status == "dispatched" &&
              candidate.outbox_status == "published"

            return "terminal_evidence_integrity"
          end
          return "terminal_evidence_integrity" if candidate.dispatch_status != "pending"
          return "terminal_evidence_integrity" unless candidate.outbox_status == "pending"

          case candidate.attempt_status
          when "started"
            if candidate.lease_expires_at && candidate.lease_expires_at > observed_at
              "actively_leased"
            else
              "stale_lease"
            end
          when "failed"
            {
              "transient" => "retryable_failure",
              "unsupported" => "terminal_unsupported",
              "evidence_integrity" => "terminal_evidence_integrity",
              "permanent" => "terminal_permanent"
            }.fetch(candidate.failure_classification, "terminal_evidence_integrity")
          when "succeeded"
            "terminal_evidence_integrity"
          end
        end

        def source_classification(candidate)
          return "terminal_evidence_integrity" unless candidate.order_id

          result = order_snapshot_source.fetch(order_id: candidate.order_id)
          return "pending_outbox" if result.found?
          return "terminal_unsupported" if result.unsupported?
          return "retryable_failure" if result.unavailable?

          "terminal_evidence_integrity"
        rescue StandardError
          "inspection_failure"
        end

        def overdue?(candidate, observed_at)
          return false if candidate.ticket_id

          reference = candidate.attempt_started_at || candidate.available_at || candidate.requested_at
          reference <= observed_at - overdue_after
        end

        def category_counts(items)
          counts = {
            "ready" => 0,
            "retryable" => 0,
            "terminal" => 0,
            "quarantined" => 0,
            "stale" => 0,
            "actively_leased" => 0,
            "accepted" => 0
          }
          items.each do |item|
            category = case item.classification
            when "pending_outbox" then "ready"
            when "retryable_failure" then "retryable"
            when "quarantined" then "quarantined"
            when "stale_lease" then "stale"
            when "actively_leased" then "actively_leased"
            when "accepted_ticket" then "accepted"
            else "terminal"
            end
            counts.fetch(category)
            counts[category] += 1
          end
          counts.freeze
        end
      end
    end
  end
end
