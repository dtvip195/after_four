module Platform
  module Notifications
    module Application
      module Contracts
        OperationalSnapshot = Data.define(
          :status_counts,
          :overdue_delivery_count,
          :stale_lease_count,
          :orphaned_provider_event_count,
          :active_suppression_count,
          :oldest_due_at,
          :observed_at
        )
      end
    end
  end
end
