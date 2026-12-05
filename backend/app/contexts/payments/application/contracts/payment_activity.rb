module Payments
  module Application
    module Contracts
      PaymentActivity = Data.define(
        :id, :activity_type, :occurred_at, :status, :method, :amount,
        :currency_code, :actor_id, :related_id, :failure_code
      )
    end
  end
end
