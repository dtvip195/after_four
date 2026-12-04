module Platform
  module AuditEvidence
    module Infrastructure
      class TransactionFiberMismatch < TransactionCapabilityMismatch
        def initialize
          super("audit capability cannot cross fibers")
        end
      end
    end
  end
end
