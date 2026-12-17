module Api
  module V1
    class WorkforceBranchSessionsController < BaseController
      include IdentitySessionAuthentication

      before_action :prevent_session_response_caching
      before_action :authenticate_identity_session!
      before_action :require_same_origin!, only: :update
      before_action :verify_identity_csrf!, only: :update

      def index
        render json: {
          memberships: branch_context.list(context: current_authorization_context),
          selected_membership_id:
            current_authorization_context.workforce_branch_membership_id
        }
      end

      def update
        selected = branch_context.select(
          context: current_authorization_context,
          cookie_value: identity_session_value,
          membership_id: params[:membership_id].to_s
        )
        return head :no_content if selected

        render_api_error(
          code: "branch_membership_required",
          message: "Tài khoản này không có quyền truy cập chi nhánh đã chọn.",
          status: :forbidden
        )
      end

      private

      def branch_context
        IdentityComposition.workforce_branch_context_use_case
      end

      def prevent_session_response_caching
        response.headers["Cache-Control"] = "no-store"
      end
    end
  end
end
