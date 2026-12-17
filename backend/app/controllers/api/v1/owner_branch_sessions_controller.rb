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
        result = IdentityComposition.owner_branch_context_use_case.select(
          context: current_owner_context,
          branch_id: params[:branch_id],
          expected_version: expected_branch_context_version
        )
        return render_api_success(data: render_snapshot(result.snapshot)) if result.selected?
        if result.stale?
          return render_api_error(
            code: "branch_context_stale",
            message: "Chi nhánh của phiên đã thay đổi. Dữ liệu máy chủ đã được trả về để đồng bộ.",
            status: :conflict,
            details: render_snapshot(result.snapshot)
          )
        end

        render_resource_not_found
      end

      private

      def render_snapshot(snapshot)
        {
          type: "owner_branch_context",
          id: current_owner_context.session_id,
          attributes: {
            selected_branch_id: snapshot.selected_branch_id,
            version: snapshot.version,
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

      def expected_branch_context_version
        match = request.headers["If-Match"]&.match(/\A"v(0|[1-9]\d*)"\z/)
        return match[1].to_i if match

        -1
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
