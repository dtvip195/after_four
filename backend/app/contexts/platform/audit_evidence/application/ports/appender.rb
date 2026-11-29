module Platform
  module AuditEvidence
    module Application
      module Ports
        module Appender
          def append(event_id:, registration:, request:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
