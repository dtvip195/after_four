module Platform
  module Notifications
    module Infrastructure
      module Persistence
        class ProviderEventRecord < ApplicationRecord
          self.table_name = "platform_notification_provider_events"

          validates :provider, :provider_event_id, :event_type, :payload_digest,
            :outcome, :occurred_at, :processed_at, presence: true
          validates :outcome, inclusion: { in: %w[applied ignored orphaned] }
        end
      end
    end
  end
end
