module Orders
  module Application
    module Ports
      module CommercialTransitionBoundary
        class RuntimeSecurityControlFailure < StandardError; end

        def open(transaction:, **)
          raise NotImplementedError
        end

        def evidence(transaction:, **)
          raise NotImplementedError
        end

        def complete(transaction:, **)
          raise NotImplementedError
        end
      end
    end
  end
end
