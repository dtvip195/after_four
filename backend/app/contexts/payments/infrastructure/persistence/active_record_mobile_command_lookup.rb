module Payments
  module Infrastructure
    module Persistence
      class ActiveRecordMobileCommandLookup
        SUPPORTED_OPERATIONS = %w[
          payment.cash.confirm
          payment.evidence.customer_claim
          payment.evidence.bank_observation
          payment.reconciliation.approve
          payment.reconciliation.reject
          payment.reconciliation.reopen
          payment.refund.request
          payment.refund.approve
          payment.refund.execute
          payment.refund.fail
        ].freeze

        def call(operation:, brand_id:, branch_id:, actor_id:, target:, idempotency_key:)
          case operation
          when "payment.cash.confirm"
            cash_receipt(brand_id:, branch_id:, actor_id:, target:, idempotency_key:)
          when "payment.evidence.customer_claim", "payment.evidence.bank_observation"
            evidence_receipt(operation:, brand_id:, branch_id:, actor_id:, target:, idempotency_key:)
          when "payment.reconciliation.approve", "payment.reconciliation.reject",
            "payment.reconciliation.reopen"
            reconciliation_receipt(operation:, brand_id:, branch_id:, actor_id:, target:, idempotency_key:)
          when "payment.refund.request"
            refund_request_receipt(brand_id:, branch_id:, actor_id:, target:, idempotency_key:)
          when "payment.refund.approve"
            refund_approval_receipt(brand_id:, branch_id:, actor_id:, target:, idempotency_key:)
          when "payment.refund.execute", "payment.refund.fail"
            refund_execution_receipt(
              operation:, brand_id:, branch_id:, actor_id:, target:, idempotency_key:
            )
          end
        end

        private

        def cash_receipt(brand_id:, branch_id:, actor_id:, target:, idempotency_key:)
          record = PaymentSettlementTransitionContextRecord.find_by(
            brand_id:, branch_id:, actor_id:, order_id: target["order_id"],
            idempotency_key:, payment_method: "cash"
          )
          return unless record&.completed_at

          {
            type: "payment_attempt", id: record.payment_attempt_id, version: nil,
            committed_at: record.completed_at
          }
        end

        def evidence_receipt(operation:, brand_id:, branch_id:, actor_id:, target:, idempotency_key:)
          source_type = operation.delete_prefix("payment.evidence.")
          record = ReconciliationEvidenceRecord.find_by(
            brand_id:, branch_id:, order_id: target["order_id"], recorded_by_actor_id: actor_id,
            idempotency_key:, source_type:
          )
          return unless record

          reconciliation = ReconciliationCaseRecord.find_by(
            brand_id:, branch_id:, order_id: target["order_id"], evidence_id: record.id
          )
          return unless reconciliation

          receipt("payment_reconciliation_case", reconciliation.id, record.created_at)
        end

        def reconciliation_receipt(
          operation:, brand_id:, branch_id:, actor_id:, target:, idempotency_key:
        )
          decision = operation.delete_prefix("payment.reconciliation.")
          decision = { "approve" => "approved", "reject" => "rejected", "reopen" => "reopened" }
            .fetch(decision)
          record = ReconciliationDecisionRecord.find_by(
            payment_reconciliation_case_id: target["case_id"], actor_id:, idempotency_key:,
            decision:
          )
          return unless record
          reconciliation = ReconciliationCaseRecord.find_by(
            id: target["case_id"], brand_id:, branch_id:, order_id: target["order_id"]
          )
          return unless reconciliation

          receipt("payment_reconciliation_case", reconciliation.id, record.decided_at)
        end

        def refund_request_receipt(brand_id:, branch_id:, actor_id:, target:, idempotency_key:)
          refund = RefundRecord.find_by(
            brand_id:, branch_id:, order_id: target["order_id"], requested_by_actor_id: actor_id,
            request_idempotency_key: idempotency_key
          )
          refund && receipt("payment_refund", refund.id, refund.requested_at)
        end

        def refund_approval_receipt(brand_id:, branch_id:, actor_id:, target:, idempotency_key:)
          refund = scoped_refund(brand_id:, branch_id:, target:)
          return unless refund
          approval = RefundApprovalRecord.find_by(
            payment_refund_id: refund.id, actor_id:, idempotency_key:
          )
          approval && receipt("payment_refund", refund.id, approval.approved_at)
        end

        def refund_execution_receipt(
          operation:, brand_id:, branch_id:, actor_id:, target:, idempotency_key:
        )
          refund = scoped_refund(brand_id:, branch_id:, target:)
          return unless refund
          attempt = RefundExecutionAttemptRecord.find_by(
            payment_refund_id: refund.id, actor_id:, idempotency_key:
          )
          return unless attempt
          return unless operation == "payment.refund.fail" ? attempt.outcome == "failed" :
            %w[pending succeeded].include?(attempt.outcome)

          receipt(
            "payment_refund", refund.id, attempt.executed_at,
            outcome: attempt.outcome == "failed" ? "failed" : "committed"
          )
        end

        def scoped_refund(brand_id:, branch_id:, target:)
          RefundRecord.find_by(
            id: target["refund_id"], brand_id:, branch_id:, order_id: target["order_id"]
          )
        end

        def receipt(type, id, committed_at, outcome: "committed")
          { type:, id:, version: nil, committed_at:, outcome: }
        end
      end
    end
  end
end
