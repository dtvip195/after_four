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
        commands.each do |command|
          operation = command.fetch("operation")
          capability = Identity::Domain::ValueObjects::PosCapability.resolve(
            api_authorization_entry.expected_capability_for(operation)
          )
          raise Platform::MobileCommandRecovery::Application::Errors::InvalidRequest unless capability
          return unless authorize_pos_business!(
            capability:,
            branch_reference: branch,
            resource_branch_reference: branch,
            capability_discriminator: operation
          )
        end

        results = MobileCommandRecoveryComposition.reconcile_use_case.call(
          commands: commands,
          brand_id: current_business_authorization.brand_id,
          branch_id: branch.value,
          actor_id: current_business_authorization.user_id
        )
        render_api_success(data: results.map { |result| MobileCommandReconciliationPresenter.render(result) })
      rescue ArgumentError
        render_resource_not_found
      end

      private

      def commands
        return @commands if defined?(@commands)

        data = request.request_parameters.fetch("data")
        value = data.respond_to?(:to_unsafe_h) ? data.to_unsafe_h : data
        unless value.is_a?(Hash) && value.keys == [ "commands" ] && value["commands"].is_a?(Array)
          raise Platform::MobileCommandRecovery::Application::Errors::InvalidRequest
        end
        @commands = value.fetch("commands").map do |command|
          command.respond_to?(:to_unsafe_h) ? command.to_unsafe_h : command
        end
      rescue KeyError, TypeError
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
