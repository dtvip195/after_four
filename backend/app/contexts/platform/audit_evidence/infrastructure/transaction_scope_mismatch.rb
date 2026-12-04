module Platform
  module AuditEvidence
    module Infrastructure
      class TransactionScopeMismatch < TransactionCapabilityMismatch
        def initialize
          super("audit capability belongs to another transaction")
        end
      end
    end
  end
end
