module Platform
  module AuditEvidence
    module Infrastructure
      class TransactionConnectionMismatch < TransactionCapabilityMismatch
        def initialize
          super("audit capability belongs to another database connection")
        end
      end
    end
  end
end
