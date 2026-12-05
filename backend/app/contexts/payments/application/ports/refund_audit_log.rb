module Payments
  module Application
    module Ports
      module RefundAuditLog
        def refund_requested(**)
          raise NotImplementedError
        end

        def refund_approved(**)
          raise NotImplementedError
        end

        def execution_recorded(**)
          raise NotImplementedError
        end
      end
    end
  end
end
