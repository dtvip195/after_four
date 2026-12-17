module Api
  module V1
    class OwnerInvitationsController < BaseController
      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :require_same_origin!

      def accept
        result = OwnerInvitationComposition.acceptance.call(
          token: params[:token],
          owner_identifier: params[:owner_id],
          password: params[:password]
        )
        if result.success?
          return render_api_success(data: { assignment: result.assignment }, status: :created)
        end

        render_api_error(
          code: result.error_code,
          message: "Lời mời chủ sở hữu không hợp lệ hoặc đã hết hạn.",
          status: result.error_code == "invitation_conflict" ? :conflict : :unprocessable_content
        )
      end

      private

      def require_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(
          code: "invalid_request",
          message: "Không thể xác minh yêu cầu chấp nhận lời mời chủ sở hữu.",
          status: :unprocessable_content
        )
      end
    end
  end
end
