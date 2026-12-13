module Api
  module V1
    module CashSessionPresenter
      module_function

      def render(snapshot)
        return nil unless snapshot

        {
          type: "cash_session",
          id: snapshot.id,
          attributes: {
            organization_id: snapshot.organization_id,
            branch_id: snapshot.branch_id,
            drawer_id: snapshot.drawer_id,
            operating_day: snapshot.operating_day.iso8601,
            sequence: snapshot.sequence,
            status: snapshot.status,
            custodian_actor_id: snapshot.custodian_actor_id,
            opening_expected: money(snapshot.opening_expected_amount),
            opening_counted: money(snapshot.opening_counted_amount),
            expected_cash: money(snapshot.expected_amount),
            closing_counted: optional_money(snapshot.closing_counted_amount),
            variance: signed_money(snapshot.variance_amount),
            count_reason: snapshot.count_reason,
            discrepancy_disposition: snapshot.discrepancy_disposition,
            forced_close: snapshot.forced_close,
            forced_close_reason: snapshot.forced_close_reason,
            movement_count: snapshot.movement_count,
            pending_handover: render_handover(snapshot.pending_handover),
            opened_at: snapshot.opened_at.iso8601(6),
            counted_at: snapshot.counted_at&.iso8601(6),
            closed_at: snapshot.closed_at&.iso8601(6)
          }
        }
      end

      def money(amount)
        { amount: amount.to_s, currency: "VND" }
      end

      def optional_money(amount)
        amount.nil? ? nil : money(amount)
      end

      def signed_money(amount)
        amount.nil? ? nil : money(amount)
      end

      def render_handover(handover)
        return unless handover

        {
          id: handover.fetch(:id),
          incoming_actor_id: handover.fetch(:incoming_actor_id),
          actual: money(handover.fetch(:actual_amount)),
          variance: money(handover.fetch(:variance_amount)),
          requested_at: handover.fetch(:requested_at).iso8601(6)
        }
      end

      def render_movement_authorization(snapshot)
        {
          type: "cash_movement_authorization",
          id: snapshot.fetch(:id),
          attributes: {
            cash_session_id: snapshot.fetch(:cash_session_id),
            movement_type: snapshot.fetch(:movement_type),
            direction: snapshot.fetch(:direction),
            amount: money(snapshot.fetch(:amount)),
            source_classification: snapshot.fetch(:source_classification),
            reason: snapshot.fetch(:reason),
            status: snapshot.fetch(:status),
            approved_by_actor_id: snapshot.fetch(:approved_by_actor_id),
            executed_by_actor_id: snapshot.fetch(:executed_by_actor_id),
            approved_at: snapshot.fetch(:approved_at).iso8601(6),
            executed_at: snapshot.fetch(:executed_at)&.iso8601(6)
          }
        }
      end
    end
  end
end
