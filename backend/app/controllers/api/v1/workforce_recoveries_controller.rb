module Api
  module V1
    class WorkforceRecoveriesController < BaseController
      SECURITY_RATE_LIMIT_STORE = ::Platform::SecurityRateLimitStore.build

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :require_same_origin!

      rate_limit to: 5, within: 15.minutes,
        by: -> { "#{request.remote_ip}:workforce-recovery" },
        store: SECURITY_RATE_LIMIT_STORE,
        with: -> { render_rate_limit_failure }

      def create
        result = WorkforceAccountRecovery.new.call(
          token: params[:token],
          password: params[:password],
          password_confirmation: params[:password_confirmation]
        )
        if result.success?
          render_api_success(data: result.data)
        else
          render_api_error(
            code: result.error_code,
            message: "Không thể hoàn tất khôi phục tài khoản nhân sự.",
            status: :unprocessable_content
          )
        end
      end

      private

      def require_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(
          code: "invalid_request",
          message: "Không thể xác minh yêu cầu.",
          status: :unprocessable_content
        )
      end

      def render_rate_limit_failure
        render_api_error(
          code: "rate_limited",
          message: "Quá nhiều lần thử khôi phục tài khoản. Vui lòng chờ rồi thử lại.",
          status: :too_many_requests,
          retryable: true
        )
      end
    end
  end
end
