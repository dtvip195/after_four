module Payments
  module Application
    module Contracts
      RefundExecutionRecovery = Data.define(
        :id, :executed_at, :outcome, :method, :failure_code, :actor_id
      )
    end
  end
end
