module Orders
  module Domain
    module Policies
      class CancellationEligibilityPolicy
        CANCELLABLE_ORDER_STATUSES = %w[draft confirmed held expired].freeze
        FINANCIAL_STATES = %w[unpaid paid unknown].freeze
        PREPARATION_STATES = %w[none queued in_progress completed].freeze

        Decision = Data.define(:allowed, :reason) do
          def allowed? = allowed
        end

        def evaluate(order_status:, total_amount:, financial_state:, preparation_state:)
          return denied(:order_not_cancellable) unless CANCELLABLE_ORDER_STATUSES.include?(order_status)
          return denied(:order_not_cancellable) unless FINANCIAL_STATES.include?(financial_state)
          return denied(:order_not_cancellable) unless PREPARATION_STATES.include?(preparation_state)
          return denied(:empty_draft) if order_status == "draft" && !positive_amount?(total_amount)
          return denied(:financial_reconciliation_required) if financial_state == "unknown"
          return denied(:refund_required) if financial_state == "paid"
          return denied(:preparation_recovery_required) unless preparation_state == "none"

          Decision.new(allowed: true, reason: nil).freeze
        end

        private

        def denied(reason) = Decision.new(allowed: false, reason:).freeze

        def positive_amount?(value)
          Integer(value).positive?
        rescue ArgumentError, TypeError
          false
        end
      end
    end
  end
end
