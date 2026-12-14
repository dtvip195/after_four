module Payments
  module Application
    module Ports
      module GrowthMetricsReadModel
        Totals = Data.define(:successful_payment_vnd, :refunded_vnd)

        def call(order_ids:)
          raise NotImplementedError
        end
      end
    end
  end
end
