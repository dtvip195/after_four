module Platform
  module AuditEvidence
    module Application
      module Errors
        class EventNotApproved < StandardError
          def initialize
            super("organization audit event is not approved")
          end
        end
      end
    end
  end
end
