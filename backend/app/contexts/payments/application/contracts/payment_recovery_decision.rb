module Payments
  module Application
    module Contracts
      PaymentRecoveryDecision = Data.define(:id, :decided_at, :outcome, :actor_id)
    end
  end
end
