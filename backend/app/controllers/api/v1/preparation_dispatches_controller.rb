module Api
  module V1
    class PreparationDispatchesController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!

      def show
        branch_reference = identity_branch_reference(params[:branch_id])
        order_reference = preparation_order_reference(params[:order_id])
        return render_resource_not_found unless branch_reference && order_reference
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::PREPARATION_DISPATCH_READ,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference
        )

        result = PreparationComposition.preparation_status_query(read_scope: current_order_read_scope).call(
          branch_reference: Preparation::Application::Contracts::BranchReference.new(branch_reference.value),
          order_reference: order_reference
        )
        return render_api_success(data: PreparationDispatchPresenter.render(result.preparation)) if result.found?
        return render_resource_not_found if result.not_found? || result.invalid?
        return render_service_unavailable if result.unavailable?

        render_internal_error
      rescue Preparation::Application::Errors::UnexpectedFailure
        render_internal_error
      end

      private

      def identity_branch_reference(value)
        Identity::Application::Contracts::IdentityBranchReference.new(value)
      rescue ArgumentError
        nil
      end

      def preparation_order_reference(value)
        Preparation::Application::Contracts::OrderReference.new(value)
      rescue ArgumentError
        nil
      end

      def render_service_unavailable
        render_api_error(
          code: "service_unavailable",
          message: "Dịch vụ tạm thời chưa sẵn sàng.",
          status: :service_unavailable,
          retryable: true
        )
      end
    end
  end
end
