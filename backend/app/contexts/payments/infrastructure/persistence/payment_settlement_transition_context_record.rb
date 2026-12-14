module Payments
  module Infrastructure
    module Persistence
      class PaymentSettlementTransitionContextRecord < ApplicationRecord
        self.table_name = "payment_settlement_transition_contexts"
      end
    end
  end
end
