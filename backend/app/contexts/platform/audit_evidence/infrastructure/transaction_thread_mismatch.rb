module Platform
  module AuditEvidence
    module Infrastructure
      class TransactionThreadMismatch < TransactionCapabilityMismatch
        def initialize
          super("audit capability cannot cross threads")
        end
      end
    end
  end
end
