module Api
  module V1
    class MobileCommandReconciliationsController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :validate_identity_session!
      before_action :require_same_origin!
      before_action :verify_identity_csrf!

      rescue_from Platform::MobileCommandRecovery::Application::Errors::InvalidRequest,
        with: :render_invalid_request

      def create
        branch = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::CATALOG_MENU_READ,
          branch_reference: branch,
          resource_branch_reference: branch
        )

        results = MobileCommandRecoveryComposition.reconcile_use_case.call(
          commands: commands,
          organization_id: current_business_authorization.organization_id,
          branch_id: branch.value,
          actor_id: current_business_authorization.user_id
        )
        render_api_success(data: results.map { |result| MobileCommandReconciliationPresenter.render(result) })
      rescue ArgumentError
        render_resource_not_found
      end

      private

      def commands
        data = request.request_parameters.fetch("data")
        value = data.respond_to?(:to_unsafe_h) ? data.to_unsafe_h : data
        unless value.is_a?(Hash) && value.keys == [ "commands" ] && value["commands"].is_a?(Array)
          raise Platform::MobileCommandRecovery::Application::Errors::InvalidRequest
        end
        value.fetch("commands").map do |command|
          command.respond_to?(:to_unsafe_h) ? command.to_unsafe_h : command
        end
      rescue KeyError
        raise Platform::MobileCommandRecovery::Application::Errors::InvalidRequest
      end

      def render_invalid_request
        render_api_error(
          code: "invalid_request",
          message: "Yêu cầu đối chiếu lệnh mobile không hợp lệ.",
          status: :unprocessable_content
        )
      end
    end
  end
end
