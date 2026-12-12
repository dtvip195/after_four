module Api
  module V1
    class PaymentRecoveryPresenter
      class << self
        def render(snapshot)
          {
            type: "payment_recovery",
            id: snapshot.order_id,
            attributes: {
              order_id: snapshot.order_id,
              recovered_at: snapshot.recovered_at.iso8601(6),
              complete: true,
              reconciliation_cases: snapshot.reconciliation_cases.map do |reconciliation_case|
                reconciliation_case_attributes(reconciliation_case)
              end,
              refunds: snapshot.refunds.map { |refund| refund_attributes(refund) }
            }
          }
        end

        private

        def reconciliation_case_attributes(reconciliation_case)
          {
            id: reconciliation_case.id,
            status: reconciliation_case.status,
            classification: reconciliation_case.classification,
            evidence: {
              id: reconciliation_case.evidence.id,
              recorded_at: reconciliation_case.evidence.recorded_at.iso8601(6),
              source_type: reconciliation_case.evidence.source_type,
              classification: reconciliation_case.evidence.classification,
              amount: money(
                reconciliation_case.evidence.amount,
                reconciliation_case.evidence.currency_code
              ),
              actor_id: reconciliation_case.evidence.actor_id
            },
            decisions: reconciliation_case.decisions.map do |decision|
              {
                id: decision.id,
                decided_at: decision.decided_at.iso8601(6),
                outcome: decision.outcome,
                actor_id: decision.actor_id
              }
            end,
            available_actions: reconciliation_case.available_actions,
            intervention_required: reconciliation_case.intervention_required
          }
        end

        def refund_attributes(refund)
          {
            id: refund.id,
            requested_at: refund.requested_at.iso8601(6),
            requested_by_actor_id: refund.requested_by_actor_id,
            amount: money(refund.amount, refund.currency_code),
            method: refund.method,
            status: refund.status,
            approved_at: refund.approved_at&.iso8601(6),
            approved_by_actor_id: refund.approved_by_actor_id,
            execution_attempts: refund.execution_attempts.map do |attempt|
              {
                id: attempt.id,
                executed_at: attempt.executed_at.iso8601(6),
                outcome: attempt.outcome,
                method: attempt.method,
                failure_code: attempt.failure_code,
                actor_id: attempt.actor_id
              }
            end,
            latest_failure_code: refund.latest_failure_code,
            available_actions: refund.available_actions,
            intervention_required: refund.intervention_required
          }
        end

        def money(amount, currency_code)
          return nil unless amount

          { amount: amount.to_s, currency: currency_code }
        end
      end
    end
  end
end
