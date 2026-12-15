module Api
  module V1
    class PlatformAdministrationController < BaseController
      include PlatformRootSessionAuthentication

      SECURITY_RATE_LIMIT_STORE = ::Platform::SecurityRateLimitStore.build

      COMMAND_ACTIONS = %i[
        create_brand update_brand transition_brand create_owner assign_owner_to_brand
        invite_initial_owner reissue_owner_invitation_token decide_owner_governance
        update_owner_identity issue_owner_recovery create_organization
        transition_organization create_branch transition_branch revoke_root_session
        request_support_access activate_support_access revoke_support_access
      ].freeze

      before_action :prevent_privileged_response_caching
      before_action :authenticate_platform_root!
      before_action :require_platform_same_origin!, only: COMMAND_ACTIONS
      before_action :verify_platform_root_csrf!, only: COMMAND_ACTIONS

      rate_limit to: 3, within: 15.minutes,
        only: :reissue_owner_invitation_token,
        by: -> { "#{request.remote_ip}:owner-invitation-token-reissue" },
        store: SECURITY_RATE_LIMIT_STORE,
        with: -> { render_reissue_rate_limit_failure }

      def overview
        render_console(:overview)
      end

      def list_brands
        render_console(:list_brands, query: params[:query], status: params[:status])
      end

      def show_brand
        render_console(:show_brand, id: params[:id])
      end

      def create_brand
        render_console(
          :create_brand,
          { name: params[:name], slug: params[:slug] },
          success_status: :created
        )
      end

      def update_brand
        render_console(:update_brand, id: params[:id], name: params[:name], slug: params[:slug])
      end

      def transition_brand
        render_console(:transition_brand, id: params[:id], status: params[:status])
      end

      def list_owners
        render_console(:list_owners, brand_id: params[:brand_id])
      end

      def create_owner
        render_console(
          :create_owner,
          {
            owner_id: params[:owner_id],
            owner_name: params[:owner_name],
            password: params[:password],
            password_confirmation: params[:password_confirmation]
          },
          success_status: :created
        )
      end

      def assign_owner_to_brand
        render_console(
          :assign_owner_to_brand,
          id: params[:id],
          owner_identity_id: params[:owner_identity_id],
          success_status: :created
        )
      end

      def invite_initial_owner
        render_console(
          :invite_initial_owner,
          { brand_id: params[:brand_id], email: params[:email], display_name: params[:display_name] },
          success_status: :created
        )
      end

      def reissue_owner_invitation_token
        render_console(
          :reissue_owner_invitation_token,
          id: params[:id],
          brand_id: params[:brand_id],
          owner_identity_id: params[:owner_identity_id],
          reason: params[:reason]
        )
      end

      def decide_owner_governance
        render_console(:decide_owner_governance,
          id: params[:id], decision: params[:decision], reason: params[:reason])
      end

      def update_owner_identity
        render_console(:update_owner_identity,
          id: params[:id], display_name: params[:display_name], status: params[:status])
      end

      def issue_owner_recovery
        render_console(:issue_owner_recovery,
          id: params[:id], reason: params[:reason], success_status: :created)
      end

      def list_organizations
        render_console(:list_organizations, brand_id: params[:brand_id])
      end

      def create_organization
        render_console(
          :create_organization,
          { brand_id: params[:brand_id], name: params[:name] },
          success_status: :created
        )
      end

      def transition_organization
        render_console(:transition_organization, id: params[:id], status: params[:status])
      end

      def list_branches
        render_console(
          :list_branches,
          brand_id: params[:brand_id],
          organization_id: params[:organization_id]
        )
      end

      def create_branch
        render_console(
          :create_branch,
          {
            brand_id: params[:brand_id], organization_id: params[:organization_id],
            name: params[:name], timezone_name: params[:timezone_name]
          },
          success_status: :created
        )
      end

      def transition_branch
        render_console(:transition_branch, id: params[:id], status: params[:status])
      end

      def list_accounts
        render_console(:list_accounts, status: params[:status])
      end

      def security_center
        render_console(:security_center)
      end

      def revoke_root_session
        render_console(:revoke_root_session, id: params[:id], reason: params[:reason])
      end

      def list_audit_events
        render_console(
          :list_audit_events,
          action: request.query_parameters[:action], actor_type: params[:actor_type],
          outcome: params[:outcome], limit: params[:limit] || 100
        )
      end

      def list_support_grants
        render_console(:list_support_grants, brand_id: params[:brand_id], status: params[:status])
      end

      def request_support_access
        render_console(
          :request_support_access,
          {
            brand_id: params[:brand_id],
            business_justification: params[:business_justification],
            scope: scope_parameter,
            duration_minutes: params[:duration_minutes]
          },
          success_status: :created
        )
      end

      def revoke_support_access
        render_console(:revoke_support_access, id: params[:id], reason: params[:reason])
      end

      def activate_support_access
        render_console(:activate_support_access, id: params[:id])
      end

      def settings
        render_console(:settings)
      end

      def operations
        render_console(:operations)
      end

      private

      def render_console(operation, input = {}, success_status: :ok, **keyword_input)
        result = PlatformAdministrationComposition.console.call(
          operation:,
          context: current_platform_context,
          input: input.merge(keyword_input).compact
        )
        return render_api_success(data: result.data, status: success_status) if result.success?

        render_console_failure(result.error_code)
      end

      def render_console_failure(code)
        status = {
          "authentication_required" => :unauthorized,
          "step_up_required" => :forbidden,
          "not_found" => :not_found,
          "conflict" => :conflict,
          "id_taken" => :conflict,
          "dependency_unavailable" => :service_unavailable,
          "invalid_input" => :unprocessable_content
        }.fetch(code, :bad_request)
        render_api_error(
          code:,
          message: code == "step_up_required" ?
            "Cần xác thực lại bằng mã TOTP mới để thực hiện thao tác này." :
            "Không thể hoàn tất yêu cầu Platform Administration.",
          status:,
          retryable: code == "dependency_unavailable"
        )
      end

      def render_reissue_rate_limit_failure
        render_api_error(
          code: "rate_limited",
          message: "Quá nhiều lần cấp lại mã lời mời Owner. Vui lòng chờ rồi thử lại.",
          status: :too_many_requests,
          retryable: true
        )
      end

      def scope_parameter
        value = params[:scope]
        return {} if value.nil?

        value.respond_to?(:to_unsafe_h) ? value.to_unsafe_h : value
      end

      def prevent_privileged_response_caching
        response.headers["Cache-Control"] = "no-store"
      end
    end
  end
end
