module Platform
  module Notifications
    module Infrastructure
      module Persistence
        class SuppressionRecord < ApplicationRecord
          self.table_name = "platform_notification_suppressions"

          validates :recipient_address_digest, :reason, :provider, :active_at, presence: true
          validates :reason, inclusion: { in: %w[bounce complaint manual] }
        end
      end
    end
  end
end
