module Payments
  module Application
    module Ports
      module LoyaltyGateway
        class Null
          def record_earning(**) = nil
          def record_refund_reversal(**) = nil
        end
      end
    end
  end
end
