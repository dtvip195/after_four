module Orders
  module Application
    module Ports
      module CancellationFinancialReader
        Snapshot = Data.define(
          :state, :refundable_amount, :currency_code, :successful_refund_amount, :blockers
        )

        def call(**)
          raise NotImplementedError
        end
      end
    end
  end
end
