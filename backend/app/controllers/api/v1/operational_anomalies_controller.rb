module Api
  module V1
    class OperationalAnomaliesController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!

      def show
        branch = branch_reference
        return unless branch
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::ORDERS_READ,
          branch_reference: branch,
          resource_branch_reference: branch,
          require_order_read_scope: true
        )

        days = params[:window_days].presence || 7
        snapshot = OperationalAnomaliesComposition.query(
          brand_id: current_business_authorization.brand_id,
          branch_id: branch.value,
          window_days: days,
          include_cash: current_business_authorization.granted_capabilities.include?(
            Identity::Domain::ValueObjects::PosCapability::CASH_SESSIONS_READ.value
          )
        )
        render_api_success(data: OperationalAnomaliesPresenter.render(snapshot))
      rescue ArgumentError
        render_api_error(
          code: "invalid_window",
          message: "Khoảng thời gian báo cáo không hợp lệ.",
          status: :bad_request
        )
      end

      private

      def branch_reference
        Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
      rescue ArgumentError
        render_resource_not_found
        nil
      end
    end
  end
end
