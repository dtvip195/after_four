module Api
  module V1
    module OrderCancellationCasePresenter
      module_function

      def render(snapshot)
        return nil unless snapshot
        {
          type: "order_cancellation_case",
          id: snapshot.fetch(:id),
          attributes: {
            brand_id: snapshot.fetch(:brand_id),
            branch_id: snapshot.fetch(:branch_id),
            order_id: snapshot.fetch(:order_id),
            status: snapshot.fetch(:status),
            order_status_snapshot: snapshot.fetch(:order_status_snapshot),
            payment_state_snapshot: snapshot.fetch(:payment_state_snapshot),
            preparation_state_snapshot: snapshot.fetch(:preparation_state_snapshot),
            refund_required: {
              amount: snapshot.fetch(:refund_required_amount).to_s,
              currency: snapshot.fetch(:currency_code)
            },
            reason: snapshot.fetch(:reason),
            requested_by_actor_id: snapshot.fetch(:requested_by_actor_id),
            approved_by_actor_id: snapshot.fetch(:approved_by_actor_id),
            executed_by_actor_id: snapshot.fetch(:executed_by_actor_id),
            closed_by_actor_id: snapshot.fetch(:closed_by_actor_id),
            requested_at: snapshot.fetch(:requested_at).iso8601(6),
            approved_at: snapshot.fetch(:approved_at)&.iso8601(6),
            executed_at: snapshot.fetch(:executed_at)&.iso8601(6),
            closed_at: snapshot.fetch(:closed_at)&.iso8601(6)
          }
        }
      end

      def render_state(state)
        eligibility = state.fetch(:eligibility)
        {
          cancellation_case: render(state.fetch(:cancellation_case)),
          eligibility: {
            cancellable: eligibility.fetch(:cancellable),
            blocker: eligibility.fetch(:blocker)
          }
        }
      end
    end
  end
end
