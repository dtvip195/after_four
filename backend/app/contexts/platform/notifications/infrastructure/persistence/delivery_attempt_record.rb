module Platform
  module Notifications
    module Infrastructure
      module Persistence
        class DeliveryAttemptRecord < ApplicationRecord
          self.table_name = "platform_notification_delivery_attempts"

          belongs_to :email_delivery,
            class_name: "Platform::Notifications::Infrastructure::Persistence::EmailDeliveryRecord",
            foreign_key: :platform_notification_email_delivery_id,
            inverse_of: :attempts

          validates :attempt_number, :lease_token, :outcome, :started_at, presence: true
          validates :outcome, inclusion: { in: %w[
            started submitted retryable_failure uncertain permanent_failure suppressed
          ] }
        end
      end
    end
  end
end
