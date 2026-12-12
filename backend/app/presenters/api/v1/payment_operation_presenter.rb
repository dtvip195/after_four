module Api
  module V1
    class PaymentOperationPresenter
      def self.render(result)
        payment = result.payment
        attempt = result.payment_attempt
        {
          type: "payment_settlement",
          id: attempt.id.to_s,
          attributes: {
            order_id: payment.order_id,
            method: attempt.method,
            funding_status: payment.funding_status,
            attempt_activity: payment.attempt_activity,
            amount: {
              amount: attempt.confirmed_amount.to_s,
              currency: attempt.currency_code
            },
            attempt_status: attempt.status,
            fully_settled_at: payment.fully_settled_at&.iso8601(6),
            preparation_status: result.preparation_dispatch&.status,
            review_status: result.review_case&.status
          }
        }
      end

      def self.render_reconciliation(reconciliation_case)
        evidence = reconciliation_case.evidence
        {
          type: "payment_reconciliation_case",
          id: reconciliation_case.id,
          attributes: {
            order_id: reconciliation_case.order_id,
            payment_id: reconciliation_case.payment_id,
            status: reconciliation_case.status,
            classification: reconciliation_case.classification,
            evidence: {
              id: evidence.id,
              source_type: evidence.source_type,
              amount: { amount: evidence.amount.to_s, currency: evidence.currency_code },
              beneficiary_configuration_version: evidence.beneficiary_configuration_version,
              beneficiary_configuration_digest: evidence.beneficiary_configuration_digest,
              observed_at: evidence.observed_at.iso8601(6)
            },
            opened_at: reconciliation_case.opened_at.iso8601(6),
            resolved_at: reconciliation_case.resolved_at&.iso8601(6)
          }
        }
      end

      def self.render_reconciliation_approval(result)
        rendered = render_reconciliation(result.reconciliation_case)
        settlement = result.settlement
        rendered[:attributes][:settlement] = {
          payment_attempt_id: settlement.payment_attempt.id.to_s,
          method: settlement.payment_attempt.method,
          status: settlement.payment_attempt.status,
          preparation_status: settlement.preparation_dispatch&.status,
          review_status: settlement.review_case&.status
        }
        rendered
      end

      def self.render_refund(refund)
        {
          type: "payment_refund",
          id: refund.id,
          attributes: {
            order_id: refund.order_id,
            payment_id: refund.payment_id,
            status: refund.status,
            method: refund.refund_method,
            amount: { amount: refund.amount.to_s, currency: refund.currency_code },
            requested_at: refund.requested_at.iso8601(6),
            approved_at: refund.approved_at&.iso8601(6),
            succeeded_at: refund.succeeded_at&.iso8601(6),
            latest_failure_code: refund.latest_failure_code
          }
        }
      end
    end
  end
end
