module Platform
  module AuditEvidence
    module Application
      module Errors
        class AccessDenied < StandardError
          def initialize
            super("trusted Brand audit access authorization is required")
          end
        end
      end
    end
  end
end
