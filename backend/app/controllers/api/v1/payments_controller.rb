module Api
  module V1
    class PaymentsController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!

      def show
        branch_reference = identity_branch_reference(params[:branch_id])
        order_reference = payment_order_reference(params[:order_id])
        return render_resource_not_found unless branch_reference && order_reference
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::PAYMENTS_READ,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference
        )

        result = PaymentComposition.payment_status_query(read_scope: current_order_read_scope).call(
          branch_reference: Payments::Application::Contracts::BranchReference.new(branch_reference.value),
          order_reference: order_reference
        )
        return render_api_success(data: PaymentStatusPresenter.render(result.payment)) if result.found?
        return render_resource_not_found if result.not_found? || result.invalid?
        return render_service_unavailable if result.unavailable?

        render_internal_error
      rescue Payments::Application::Errors::UnexpectedFailure
        render_internal_error
      end

      def bank_transfer_instructions
        branch_reference = identity_branch_reference(params[:branch_id])
        order_reference = payment_order_reference(params[:order_id])
        return render_resource_not_found unless branch_reference && order_reference
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::PAYMENTS_READ,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference
        )

        result = PaymentComposition.bank_transfer_instructions_query(read_scope: current_order_read_scope).call(
          branch_reference: Payments::Application::Contracts::BranchReference.new(branch_reference.value),
          order_reference: order_reference
        )
        if result.found?
          return render_api_success(data: BankTransferInstructionsPresenter.render(result.instructions))
        end
        return render_resource_not_found if result.not_found? || result.invalid?
        return render_service_unavailable if result.unavailable?

        render_configuration_unavailable
      rescue Payments::Application::Errors::UnexpectedFailure
        render_internal_error
      end

      private

      def identity_branch_reference(value)
        Identity::Application::Contracts::IdentityBranchReference.new(value)
      rescue ArgumentError
        nil
      end

      def payment_order_reference(value)
        Payments::Application::Contracts::OrderReference.new(value)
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

      def render_configuration_unavailable
        render_api_error(
          code: "bank_transfer_configuration_invalid",
          message: "Cấu hình chuyển khoản ngân hàng không hợp lệ.",
          status: :service_unavailable,
          retryable: false
        )
      end
    end
  end
end
