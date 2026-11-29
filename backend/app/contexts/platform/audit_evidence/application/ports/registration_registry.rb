module Platform
  module AuditEvidence
    module Application
      module Ports
        module RegistrationRegistry
          def fetch(_producer_operation)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
