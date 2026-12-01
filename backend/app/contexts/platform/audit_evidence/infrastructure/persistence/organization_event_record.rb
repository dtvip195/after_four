module Platform
  module AuditEvidence
    module Infrastructure
      module Persistence
        class OrganizationEventRecord < Record
          self.table_name = "organization_audit_events"
        end
      end
    end
  end
end
