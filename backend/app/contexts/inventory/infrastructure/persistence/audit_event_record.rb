module Inventory
  module Infrastructure
    module Persistence
      class AuditEventRecord < ApplicationRecord
        self.table_name = "inventory_audit_events"
        self.record_timestamps = false
      end
    end
  end
end
