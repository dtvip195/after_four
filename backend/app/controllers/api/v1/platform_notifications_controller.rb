module Api
  module V1
    class PlatformNotificationsController < BaseController
      include PlatformRootSessionAuthentication
      include NotificationInboxRendering

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :authenticate_platform_root!
      before_action :require_platform_same_origin!, only: %i[mark_read mark_all_read]
      before_action :verify_platform_root_csrf!, only: %i[mark_read mark_all_read]

      def index
        render_notification_inbox(
          recipient_kind: "platform_root",
          recipient_reference: "platform-root"
        )
      end

      def mark_read
        render_notification_read(
          recipient_kind: "platform_root",
          recipient_reference: "platform-root"
        )
      end

      def mark_all_read
        render_all_notifications_read(
          recipient_kind: "platform_root",
          recipient_reference: "platform-root"
        )
      end
    end
  end
end
