module Payments
  module Application
    module Ports
      module SettlementTransitionBoundary
        Context = Data.define(:id, :decided_at, :replayed)
        class RuntimeSecurityControlFailure < StandardError; end

        def open(transaction:, **)
          raise NotImplementedError
        end

        def complete(transaction:, context_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
