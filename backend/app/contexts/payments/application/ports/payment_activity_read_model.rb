module Payments
  module Application
    module Ports
      module PaymentActivityReadModel
        Fact = Data.define(
          :id, :activity_type, :occurred_at, :status, :method, :amount,
          :currency_code, :actor_id, :related_id, :failure_code
        )

        def list(**)
          raise NotImplementedError
        end
      end
    end
  end
end
