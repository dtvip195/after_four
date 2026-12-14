module Payments
  module Infrastructure
    module Persistence
      class ActiveRecordMobileCommandLookup
        SUPPORTED_OPERATIONS = %w[payment.cash.confirm].freeze

        def call(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          return unless operation == "payment.cash.confirm"
          record = PaymentSettlementTransitionContextRecord.find_by(
            organization_id:, branch_id:, actor_id:, order_id: target["order_id"],
            idempotency_key:, payment_method: "cash"
          )
          return unless record&.completed_at

          {
            type: "payment_attempt", id: record.payment_attempt_id, version: nil,
            committed_at: record.completed_at
          }
        end
      end
    end
  end
end
