module Platform
  module AuditEvidence
    module Application
      module Errors
        class AccessDenied < StandardError
          def initialize
            super("trusted Organization audit access authorization is required")
          end
        end
      end
    end
  end
end
