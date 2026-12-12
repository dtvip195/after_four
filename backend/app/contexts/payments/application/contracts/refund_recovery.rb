module Payments
  module Application
    module Contracts
      RefundRecovery = Data.define(
        :id, :requested_at, :requested_by_actor_id, :amount, :currency_code,
        :method, :status, :approved_at, :approved_by_actor_id, :execution_attempts,
        :latest_failure_code, :available_actions, :intervention_required
      )
    end
  end
end
