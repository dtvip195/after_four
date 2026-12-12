module Payments
  module Application
    module Contracts
      PaymentRecoverySnapshot = Data.define(
        :order_id, :recovered_at, :reconciliation_cases, :refunds
      )
    end
  end
end
