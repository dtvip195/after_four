module Platform
  module AuditEvidence
    module Infrastructure
      class TransactionOwnershipMismatch < TransactionIdentityMismatch
        def initialize
          super("audit transaction ownership is ambiguous")
        end
      end
    end
  end
end
