module Payments
  module Application
    module Ports
      module ReconciliationAuditLog
        def evidence_recorded(**)
          raise NotImplementedError
        end

        def case_approved(**)
          raise NotImplementedError
        end

        def case_rejected(**)
          raise NotImplementedError
        end

        def case_reopened(**)
          raise NotImplementedError
        end
      end
    end
  end
end
