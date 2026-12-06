module Platform
  module Notifications
    module Infrastructure
      module Persistence
        class NotificationRecord < ApplicationRecord
          self.table_name = "platform_notifications"

          has_one :email_delivery,
            class_name: "Platform::Notifications::Infrastructure::Persistence::EmailDeliveryRecord",
            foreign_key: :platform_notification_id,
            inverse_of: :notification,
            dependent: :restrict_with_exception

          validates :recipient_kind, :recipient_reference, :source_event_key, :event_type,
            :category, :severity, :title, :body, :occurred_at, presence: true
          validates :recipient_kind,
            inclusion: { in: %w[platform_root owner workforce workforce_invitee] }
          validates :severity, inclusion: { in: %w[info important critical] }
        end
      end
    end
  end
end
