module Platform
  module AuditEvidence
    module Infrastructure
      class TransactionIdentityMismatch < StandardError
        def initialize
          super("audit transaction identity could not be proven")
        end
      end
    end
  end
end
