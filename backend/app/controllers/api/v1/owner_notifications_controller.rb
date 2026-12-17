module Api
  module V1
    class OwnerNotificationsController < BaseController
      include OwnerSessionAuthentication
      include NotificationInboxRendering

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :authenticate_owner!
      before_action :require_owner_same_origin!, only: %i[mark_read mark_all_read]
      before_action :verify_owner_csrf!, only: %i[mark_read mark_all_read]

      def index
        render_notification_inbox(
          recipient_kind: "owner",
          recipient_reference: current_owner_context.owner_identity_id
        )
      end

      def mark_read
        render_notification_read(
          recipient_kind: "owner",
          recipient_reference: current_owner_context.owner_identity_id
        )
      end

      def mark_all_read
        render_all_notifications_read(
          recipient_kind: "owner",
          recipient_reference: current_owner_context.owner_identity_id
        )
      end

      private

      def require_owner_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(code: "invalid_request", message: "Không thể xác minh yêu cầu của chủ sở hữu.",
          status: :unprocessable_content)
      end
    end
  end
end
