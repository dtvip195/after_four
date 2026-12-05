module Payments
  module Application
    module Ports
      module RefundExecutionGateway
        Decision = Data.define(
          :outcome, :evidence_digest, :external_reference_digest, :failure_code
        )

        def decide(**)
          raise NotImplementedError
        end
      end
    end
  end
end
