module Payments
  module Application
    module Contracts
      PaymentRecoveryEvidence = Data.define(
        :id, :recorded_at, :source_type, :classification, :amount,
        :currency_code, :actor_id
      )
    end
  end
end
