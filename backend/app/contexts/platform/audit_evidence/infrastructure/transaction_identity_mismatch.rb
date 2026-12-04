module Platform
  module AuditEvidence
    module Infrastructure
      class TransactionIdentityMismatch < StandardError
        def initialize(message = "audit transaction identity could not be proven")
          super(message)
        end
      end
    end
  end
end
