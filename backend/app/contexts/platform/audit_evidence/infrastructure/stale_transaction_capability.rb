module Platform
  module AuditEvidence
    module Infrastructure
      class StaleTransactionCapability < TransactionCapabilityMismatch
        def initialize
          super("audit capability is stale or invalid")
        end
      end
    end
  end
end
