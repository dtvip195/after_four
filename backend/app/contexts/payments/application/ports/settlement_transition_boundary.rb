module Payments
  module Application
    module Ports
      module SettlementTransitionBoundary
        Context = Data.define(:id, :decided_at, :replayed)
        class RuntimeSecurityControlFailure < StandardError; end
        class BusinessConflict < StandardError
          attr_reader :code

          def initialize(code, message)
            @code = code
            super(message)
          end
        end

        def open(transaction:, **)
          raise NotImplementedError
        end

        def complete(transaction:, context_id:, brand_audit_event_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
