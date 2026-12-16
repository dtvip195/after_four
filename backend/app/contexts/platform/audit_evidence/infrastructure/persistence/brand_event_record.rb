module Platform
  module AuditEvidence
    module Infrastructure
      module Persistence
        class BrandEventRecord < Record
          self.table_name = "brand_audit_events"
        end
      end
    end
  end
end
