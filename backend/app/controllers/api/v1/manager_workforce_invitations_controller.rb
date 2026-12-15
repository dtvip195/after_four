module Api
  module V1
    class ManagerWorkforceInvitationsController < BaseController
      include IdentitySessionAuthentication

      SECURITY_RATE_LIMIT_STORE = ::Platform::SecurityRateLimitStore.build

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :authenticate_identity_session!
      before_action :require_same_origin!
      before_action :verify_identity_csrf!

      rate_limit to: 10, within: 5.minutes,
        by: -> { "#{current_authorization_context&.user_id}:manager-workforce-invitation" },
        store: SECURITY_RATE_LIMIT_STORE,
        with: -> { render_rate_limit_failure }

      def create
        result = DelegatedWorkforceInvitationProvisioning.new.call(
          context: current_authorization_context,
          delegation_id: params[:delegation_id],
          email: params[:email],
          username: params[:username]
        )
        if result.success?
          render_api_success(data: result.data, status: :created)
        else
          unavailable = result.error_code == "dependency_unavailable"
          render_api_error(
            code: result.error_code,
            message: "Không thể tạo lời mời nhân sự trong phạm vi được ủy quyền.",
            status: unavailable ? :service_unavailable : :unprocessable_content,
            retryable: unavailable
          )
        end
      end

      private

      def render_rate_limit_failure
        render_api_error(
          code: "rate_limited",
          message: "Quá nhiều lần thử tạo lời mời nhân sự. Vui lòng chờ rồi thử lại.",
          status: :too_many_requests,
          retryable: true
        )
      end
    end
  end
end
