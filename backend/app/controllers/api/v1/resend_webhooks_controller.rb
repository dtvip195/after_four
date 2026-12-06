module Api
  module V1
    class ResendWebhooksController < BaseController
      SECURITY_RATE_LIMIT_STORE = ::Platform::SecurityRateLimitStore.build

      before_action { response.headers["Cache-Control"] = "no-store" }

      rate_limit to: 120, within: 1.minute,
        by: -> { "#{request.remote_ip}:resend-webhook" },
        store: SECURITY_RATE_LIMIT_STORE,
        with: -> { head :too_many_requests }

      def create
        PlatformNotificationsComposition.webhook_processor.call(
          payload: request.raw_post,
          headers: {
            "svix-id" => request.headers["svix-id"],
            "svix-timestamp" => request.headers["svix-timestamp"],
            "svix-signature" => request.headers["svix-signature"]
          }
        )
        head :no_content
      rescue Platform::Notifications::Application::Errors::InvalidWebhook
        Rails.logger.warn({
          event: "resend_webhook_rejected",
          request_id: request.request_id
        }.to_json)
        head :unauthorized
      rescue Platform::Notifications::Application::Errors::DeliveryUnavailable
        Rails.logger.error({
          event: "resend_webhook_processing_unavailable",
          request_id: request.request_id
        }.to_json)
        head :service_unavailable
      end
    end
  end
end
