module Api
  module V1
    class WorkforceBranchSessionsController < BaseController
      include IdentitySessionAuthentication

      before_action :prevent_session_response_caching
      before_action :authenticate_identity_session!
      before_action :require_same_origin!, only: :update
      before_action :verify_identity_csrf!, only: :update

      def index
        state = branch_context.state(context: current_authorization_context)
        return render_branch_context_unavailable unless state

        render json: {
          memberships: branch_context.list(context: current_authorization_context),
          selected_membership_id: state.fetch(:membership_id),
          version: state.fetch(:version)
        }
      end

      def update
        result = branch_context.select(
          context: current_authorization_context,
          cookie_value: identity_session_value,
          membership_id: params[:membership_id].to_s,
          expected_version: expected_branch_context_version
        )
        if result[:status] == :selected
          return render_api_success(data: {
            type: "workforce_branch_context",
            id: current_authorization_context.session_id,
            attributes: {
              selected_membership_id: result.fetch(:membership_id),
              version: result.fetch(:version)
            }
          })
        end
        if result[:status] == :stale
          return render_api_error(
            code: "branch_context_stale",
            message: "Chi nhánh của phiên đã thay đổi. Dữ liệu máy chủ đã được trả về để đồng bộ.",
            status: :conflict,
            details: {
              selected_membership_id: result[:membership_id],
              version: result[:version]
            }
          )
        end

        render_api_error(
          code: "branch_membership_required",
          message: "Tài khoản này không có quyền truy cập chi nhánh đã chọn.",
          status: :forbidden
        )
      end

      private

      def expected_branch_context_version
        match = request.headers["If-Match"]&.match(/\A"v(0|[1-9]\d*)"\z/)
        return match[1].to_i if match

        -1
      end

      def branch_context
        IdentityComposition.workforce_branch_context_use_case
      end

      def prevent_session_response_caching
        response.headers["Cache-Control"] = "no-store"
      end

      def render_branch_context_unavailable
        render_api_error(
          code: "service_unavailable",
          message: "Phạm vi Chi nhánh tạm thời chưa sẵn sàng.",
          status: :service_unavailable,
          retryable: true
        )
      end
    end
  end
end
