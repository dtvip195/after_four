module Platform
  module Notifications
    module Infrastructure
      module Persistence
        class EmailDeliveryRecord < ApplicationRecord
          self.table_name = "platform_notification_email_deliveries"

          belongs_to :notification,
            class_name: "Platform::Notifications::Infrastructure::Persistence::NotificationRecord",
            foreign_key: :platform_notification_id,
            inverse_of: :email_delivery
          has_many :attempts,
            class_name: "Platform::Notifications::Infrastructure::Persistence::DeliveryAttemptRecord",
            foreign_key: :platform_notification_email_delivery_id,
            inverse_of: :email_delivery,
            dependent: :restrict_with_exception

          validates :provider, :idempotency_key, :recipient_address_digest,
            :recipient_address_ciphertext, :payload_ciphertext, :status, :available_at,
            presence: true
          validates :status, inclusion: { in: %w[
            pending processing retryable_failure uncertain submitted delivered delayed
            bounced complained suppressed permanent_failure superseded
          ] }
        end
      end
    end
  end
end
