module Api
  module V1
    class WorkforceInvitationsController < BaseController
      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :require_same_origin!

      def accept
        result = WorkforceAccessInvitationComposition.accept_use_case.call(
          token: params[:token], password: params[:password],
          password_confirmation: params[:password_confirmation]
        )
        if result.success?
          render_api_success(data: result.data, status: :created)
        else
          render_api_error(code: result.error_code,
            message: "The workforce invitation could not be accepted.",
            status: :unprocessable_content)
        end
      end

      private

      def require_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(code: "invalid_request", message: "The request could not be verified.",
          status: :unprocessable_content)
      end
    end
  end
end
