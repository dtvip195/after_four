module Platform
  module AuditEvidence
    module Infrastructure
      class TransactionIsolationMismatch < TransactionIdentityMismatch
        def initialize
          super("audit transaction isolation is incompatible")
        end
      end
    end
  end
end
