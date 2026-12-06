module Api
  module V1
    class WorkforceNotificationsController < BaseController
      include IdentitySessionAuthentication
      include NotificationInboxRendering

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :authenticate_identity_session!
      before_action :require_same_origin!, only: %i[mark_read mark_all_read]
      before_action :verify_identity_csrf!, only: %i[mark_read mark_all_read]

      def index
        render_notification_inbox(
          recipient_kind: "workforce",
          recipient_reference: current_authorization_context.user_id
        )
      end

      def mark_read
        render_notification_read(
          recipient_kind: "workforce",
          recipient_reference: current_authorization_context.user_id
        )
      end

      def mark_all_read
        render_all_notifications_read(
          recipient_kind: "workforce",
          recipient_reference: current_authorization_context.user_id
        )
      end
    end
  end
end
