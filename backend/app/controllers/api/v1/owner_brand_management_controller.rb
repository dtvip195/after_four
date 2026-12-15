module Api
  module V1
    class OwnerBrandManagementController < BaseController
      include OwnerSessionAuthentication

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :authenticate_owner!
      before_action :require_owner_same_origin!, only: %i[
        create_branch transition_branch create_account transition_account
      ]
      before_action :verify_owner_csrf!, only: %i[
        create_branch transition_branch create_account transition_account
      ]

      def list_branches
        render_result(branches.call(operation: :list_branches, context: current_owner_context))
      end

      def create_branch
        render_result(
          branches.call(
            operation: :create_branch,
            context: current_owner_context,
            name: params[:name],
            timezone_name: params[:timezone_name]
          ),
          status: :created
        )
      end

      def transition_branch
        render_result(branches.call(
          operation: :transition_branch,
          context: current_owner_context,
          id: params[:id],
          status: params[:status]
        ))
      end

      def list_accounts
        render_result(accounts.call(operation: :list_accounts, context: current_owner_context))
      end

      def create_account
        render_result(
          accounts.call(
            operation: :create_account,
            context: current_owner_context,
            account_id: params[:account_id],
            account_name: params[:account_name],
            classification: params[:classification],
            password: params[:password],
            password_confirmation: params[:password_confirmation]
          ),
          status: :created
        )
      end

      def transition_account
        render_result(accounts.call(
          operation: :transition_account,
          context: current_owner_context,
          id: params[:id],
          status: params[:status]
        ))
      end

      private

      def branches
        OwnerBrandManagementComposition.branches
      end

      def accounts
        OwnerBrandManagementComposition.workforce_accounts
      end

      def render_result(result, status: :ok)
        return render(json: result.payload, status:) if result.success?

        render_api_error(
          code: result.error_code,
          message: "The Brand management request could not be completed.",
          status: result.error_code == "invalid_input" ? :unprocessable_content : :forbidden
        )
      end

      def require_owner_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(
          code: "invalid_request",
          message: "The Owner request could not be verified.",
          status: :unprocessable_content
        )
      end
    end
  end
end
