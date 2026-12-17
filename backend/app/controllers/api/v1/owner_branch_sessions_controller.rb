module Api
  module V1
    class OwnerBranchSessionsController < BaseController
      include OwnerSessionAuthentication

      before_action :authenticate_owner!
      before_action :require_owner_same_origin!, only: :update
      before_action :verify_owner_csrf!, only: :update

      def show
        snapshot = IdentityComposition.owner_branch_context_use_case.list(
          context: current_owner_context
        )
        return render_branch_context_unavailable unless snapshot

        render_api_success(data: render_snapshot(snapshot))
      end

      def update
        snapshot = IdentityComposition.owner_branch_context_use_case.select(
          context: current_owner_context,
          branch_id: params[:branch_id]
        )
        return render_resource_not_found unless snapshot

        render_api_success(data: render_snapshot(snapshot))
      end

      private

      def render_snapshot(snapshot)
        {
          type: "owner_branch_context",
          id: current_owner_context.session_id,
          attributes: {
            selected_branch_id: snapshot.selected_branch_id,
            role_key: "owner",
            capability_codes: AccessControl::Domain::PermissionCatalogue.identifiers,
            branches: snapshot.branches.map do |branch|
              {
                id: branch.id,
                name: branch.name,
                timezone_name: branch.timezone_name
              }
            end
          }
        }
      end

      def require_owner_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(
          code: "invalid_request",
          message: "Không thể xác minh yêu cầu chọn chi nhánh.",
          status: :unprocessable_content
        )
      end

      def render_resource_not_found
        render_api_error(
          code: "resource_not_found",
          message: "Không tìm thấy chi nhánh đang hoạt động trong thương hiệu của bạn.",
          status: :not_found
        )
      end

      def render_branch_context_unavailable
        render_api_error(
          code: "service_unavailable",
          message: "Danh sách chi nhánh tạm thời chưa sẵn sàng.",
          status: :service_unavailable,
          retryable: true
        )
      end
    end
  end
end
