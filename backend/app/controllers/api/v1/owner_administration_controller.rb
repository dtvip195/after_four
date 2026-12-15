module Api
  module V1
    class OwnerAdministrationController < BaseController
      include OwnerSessionAuthentication

      COMMANDS = %i[
        create_organization create_branch configure_branch activate_branch suspend_branch
        invite_workforce invite_owner_workforce
        configure_bank_beneficiary revoke_bank_beneficiary_configuration create_governance_proposal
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

      def list_branch_onboarding
        render_owner_operation(:list_branch_onboarding, brand_id: params[:brand_id],
          organization_id: params[:organization_id])
      end

      def integration_status
        render_owner_operation(:integration_status, brand_id: params[:brand_id])
      end

      def growth_overview
        render_owner_operation(:growth_overview, brand_id: params[:brand_id])
      end

      def configure_branch
        input = {
          brand_id: params[:brand_id], id: params[:id],
          settings: params.require(:settings).permit(:service_mode, :opening_time, :closing_time).to_h,
          expected_version: expected_version!
        }
        return unless require_branch_step_up!("configure", input)
        render_owner_operation(:configure_branch, input)
      end

      def activate_branch
        input = { brand_id: params[:brand_id], id: params[:id], expected_version: expected_version! }
        return unless require_branch_step_up!("activate", input)
        render_owner_operation(:activate_branch, input)
      end

      def suspend_branch
        input = { brand_id: params[:brand_id], id: params[:id], expected_version: expected_version! }
        return unless require_branch_step_up!("suspend", input)
        render_owner_operation(:suspend_branch, input)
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

      def invite_owner_workforce
        input = {
          brand_id: params[:brand_id], organization_id: params[:organization_id],
          branch_id: params[:branch_id], username: params[:username]
        }
        return unless require_owner_step_up!(
          action_code: "platform.owner.business_access.invite",
          target_id: params[:brand_id],
          intent: owner_command_intent(
            resource_type: "owner_business_access_invitation",
            resource_reference: params[:brand_id],
            decision: "invite",
            attributes: input
          )
        )
        render_owner_operation(:invite_owner_workforce, input, status: :created)
      end

      def list_bank_beneficiary_configurations
        render_owner_operation(
          :list_bank_beneficiary_configurations,
          brand_id: params[:brand_id]
        )
      end

      def configure_bank_beneficiary
        input = {
          brand_id: params[:brand_id], organization_id: params[:organization_id],
          branch_id: params[:branch_id], bank_name: params[:bank_name],
          account_holder: params[:account_holder], account_number: params[:account_number],
          qr_payload: params[:qr_payload]
        }
        return unless require_owner_step_up!(
          action_code: "platform.owner.bank_beneficiary.configure",
          target_id: params[:branch_id],
          intent: owner_command_intent(
            resource_type: "bank_beneficiary_configuration",
            resource_reference: params[:branch_id],
            decision: "configure",
            attributes: input
          )
        )
        render_owner_operation(:configure_bank_beneficiary, input, status: :created)
      end

      def revoke_bank_beneficiary_configuration
        input = { brand_id: params[:brand_id], id: params[:id], reason: params[:reason] }
        return unless require_owner_step_up!(
          action_code: "platform.owner.bank_beneficiary.revoke",
          target_id: params[:id],
          intent: owner_command_intent(
            resource_type: "bank_beneficiary_configuration",
            resource_reference: params[:id],
            decision: "revoke",
            attributes: { "brand_id" => params[:brand_id], "reason" => params[:reason] }
          )
        )
        render_owner_operation(:revoke_bank_beneficiary_configuration, input)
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
        input = {
          brand_id: params[:brand_id], user_id: params[:id], reason: params[:reason]
        }
        intent = owner_command_intent(
          resource_type: "workforce_account_recovery",
          resource_reference: params[:id],
          decision: "issue",
          attributes: input
        )
        assurance_reference = require_owner_step_up!(
          action_code: "platform.owner.workforce.recovery.issue",
          target_id: params[:id],
          intent:
        )
        return unless assurance_reference

        render_owner_operation(
          :issue_workforce_recovery,
          input.merge(
            owner_assurance_reference: assurance_reference,
            owner_assurance_intent_digest: intent.digest
          ),
          status: :created
        )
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

      def require_branch_step_up!(decision, input)
        require_owner_step_up!(
          action_code: "platform.owner.branch.#{decision}",
          target_id: params[:id],
          intent: owner_command_intent(
            resource_type: "branch_onboarding", resource_reference: params[:id],
            decision:, attributes: input
          )
        )
      end

      def expected_version!
        value = request.headers["If-Match"]&.match(/\A"v(0|[1-9]\d*)"\z/)&.[](1)
        raise ActionController::ParameterMissing, "If-Match" unless value
        value.to_i
      end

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
          "Owner cuối cùng đang hoạt động không thể rời Brand. Hãy bổ nhiệm và kích hoạt một Owner khác trước."
        else
          "Không thể hoàn tất yêu cầu quản trị Brand của Owner."
        end
        render_api_error(code: result.error_code,
          message:,
          status: failure_status,
          retryable: result.error_code == "dependency_unavailable")
      end

      def require_owner_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(code: "invalid_request", message: "Không thể xác minh yêu cầu của Owner.",
          status: :unprocessable_content)
      end

      def require_owner_step_up!(action_code:, target_id:, intent:)
        consumption_reference = request.request_id.to_s.downcase
        consumption_reference = SecureRandom.uuid unless
          Identity::Application::Contracts::SafeFailureReference.valid_value?(consumption_reference)
        result = owner_authentication.call(
          operation: :assurance_valid,
          context: current_owner_context,
          action_code: action_code,
          target_id: target_id,
          intent: intent,
          consume: true,
          consumption_reference: consumption_reference
        )
        return consumption_reference if result.success?

        render_api_error(
          code: "reauthentication_required",
          message: "Vui lòng xác thực lại trước khi gửi lệnh đặc quyền của Owner.",
          status: :forbidden
        )
        false
      end

      def owner_command_intent(resource_type:, resource_reference:, decision:, attributes:)
        Identity::Application::Contracts::BusinessActionIntent.new(
          resource_type: resource_type,
          resource_reference: resource_reference,
          approval_decision: decision,
          attributes: attributes.transform_keys(&:to_s)
        )
      end
    end
  end
end
