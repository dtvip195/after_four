module Api
  module V1
    class OwnerAdministrationController < BaseController
      include OwnerSessionAuthentication

      COMMANDS = %i[
        create_organization create_branch invite_workforce create_governance_proposal
        decide_governance_proposal cancel_governance_proposal approve_support_access revoke_support_access
        transition_workforce cancel_workforce_invitation create_workforce_delegation
        revoke_workforce_delegation issue_workforce_recovery
      ].freeze

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :authenticate_owner!
      before_action :require_owner_same_origin!, only: COMMANDS
      before_action :verify_owner_csrf!, only: COMMANDS

      def dashboard
        render_owner_operation(:dashboard)
      end

      def list_organizations
        render_owner_operation(:list_organizations, brand_id: params[:brand_id])
      end

      def create_organization
        render_owner_operation(:create_organization,
          { brand_id: params[:brand_id], name: params[:name] }, status: :created)
      end

      def list_branches
        render_owner_operation(:list_branches, brand_id: params[:brand_id],
          organization_id: params[:organization_id])
      end

      def create_branch
        render_owner_operation(:create_branch, {
          brand_id: params[:brand_id], organization_id: params[:organization_id],
          name: params[:name], timezone_name: params[:timezone_name]
        }, status: :created)
      end

      def list_workforce
        render_owner_operation(:list_workforce, brand_id: params[:brand_id],
          organization_id: params[:organization_id])
      end

      def invite_workforce
        render_owner_operation(:invite_workforce, {
          brand_id: params[:brand_id], organization_id: params[:organization_id],
          branch_id: params[:branch_id], role_code: params[:role_code],
          email: params[:email], username: params[:username]
        }, status: :created)
      end

      def transition_workforce
        render_owner_operation(:transition_workforce, {
          brand_id: params[:brand_id], user_id: params[:id],
          status: params[:status], reason: params[:reason]
        })
      end

      def cancel_workforce_invitation
        render_owner_operation(:cancel_workforce_invitation,
          brand_id: params[:brand_id], id: params[:id], reason: params[:reason])
      end

      def create_workforce_delegation
        render_owner_operation(:create_workforce_delegation, {
          brand_id: params[:brand_id], organization_id: params[:organization_id],
          branch_id: params[:branch_id], manager_user_id: params[:manager_user_id],
          duration_hours: params[:duration_hours]
        }, status: :created)
      end

      def revoke_workforce_delegation
        render_owner_operation(:revoke_workforce_delegation,
          brand_id: params[:brand_id], id: params[:id], reason: params[:reason])
      end

      def issue_workforce_recovery
        render_owner_operation(:issue_workforce_recovery,
          brand_id: params[:brand_id], user_id: params[:id], reason: params[:reason],
          status: :created)
      end

      def list_governance_proposals
        render_owner_operation(:list_governance_proposals, brand_id: params[:brand_id])
      end

      def create_governance_proposal
        render_owner_operation(:create_governance_proposal, {
          brand_id: params[:brand_id], action: params[:action_code], reason: params[:reason],
          target_email: params[:target_email], target_display_name: params[:target_display_name],
          target_membership_id: params[:target_membership_id]
        }, status: :created)
      end

      def decide_governance_proposal
        render_owner_operation(:decide_governance_proposal, {
          brand_id: params[:brand_id], proposal_id: params[:id],
          decision: params[:decision], reason: params[:reason]
        })
      end

      def cancel_governance_proposal
        render_owner_operation(:cancel_governance_proposal, {
          brand_id: params[:brand_id], proposal_id: params[:id], reason: params[:reason]
        })
      end

      def list_support_access
        render_owner_operation(:list_support_access, brand_id: params[:brand_id])
      end

      def approve_support_access
        render_owner_operation(:approve_support_access,
          brand_id: params[:brand_id], id: params[:id])
      end

      def revoke_support_access
        render_owner_operation(:revoke_support_access,
          brand_id: params[:brand_id], id: params[:id], reason: params[:reason])
      end

      private

      def render_owner_operation(operation, input = {}, status: :ok, **keywords)
        result = OwnerAdministrationComposition.use_case.call(
          operation:,
          context: current_owner_context,
          input: input.merge(keywords).compact
        )
        return render_api_success(data: result.data, status:) if result.success?

        failure_status = { "authentication_required" => :unauthorized,
                           "not_found" => :not_found,
                           "conflict" => :conflict,
                           "final_owner_continuity_required" => :conflict,
                           "dependency_unavailable" => :service_unavailable,
                           "invalid_input" => :unprocessable_content }.fetch(result.error_code, :bad_request)
        message = if result.error_code == "final_owner_continuity_required"
          "The final active Owner cannot depart; appoint and activate another equal Owner first."
        else
          "The Brand Owner administration request could not be completed."
        end
        render_api_error(code: result.error_code,
          message:,
          status: failure_status,
          retryable: result.error_code == "dependency_unavailable")
      end

      def require_owner_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(code: "invalid_request", message: "The Owner request could not be verified.",
          status: :unprocessable_content)
      end
    end
  end
end
