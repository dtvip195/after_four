module Payments
  module Application
    module Ports
      module CashLedger
        class Null
          def record_receipt(**) = nil
          def record_refund(**) = nil
        end

        def record_receipt(**)
          raise NotImplementedError
        end

        def record_refund(**)
          raise NotImplementedError
        end
      end
    end
  end
end
