module Api
  module V1
    class OwnerPermissionSettingsController < BaseController
      include OwnerSessionAuthentication

      MUTATIONS = %i[
        create_profile create_revision publish_revision archive_profile
        assign_account end_assignment
      ].freeze

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :authenticate_owner!
      before_action :require_owner_same_origin!, only: MUTATIONS
      before_action :verify_owner_csrf!, only: MUTATIONS

      def catalogue
        render_result(:catalogue)
      end

      def list_profiles
        render_result(:list_profiles)
      end

      def list_assignments
        render_result(:list_assignments)
      end

      def directory
        render_result(:directory)
      end

      def create_profile
        render_result(
          :create_profile,
          revision_input,
          status: :created
        )
      end

      def create_revision
        render_result(
          :create_revision,
          revision_input.merge(profile_id: params[:profile_id]),
          status: :created
        )
      end

      def publish_revision
        render_result(
          :publish_revision,
          profile_id: params[:profile_id],
          revision_id: params[:revision_id]
        )
      end

      def archive_profile
        render_result(:archive_profile, profile_id: params[:profile_id])
      end

      def assign_account
        render_result(
          :assign_account,
          {
            user_id: params[:user_id],
            branch_id: params[:branch_id],
            permission_profile_revision_id: params[:permission_profile_revision_id]
          },
          status: :created
        )
      end

      def end_assignment
        render_result(
          :end_assignment,
          membership_id: params[:membership_id],
          reason: params[:reason]
        )
      end

      private

      def render_result(operation, input = {}, status: :ok, **keyword_input)
        result = AccessControlComposition.permission_settings.call(
          operation:,
          context: current_owner_context,
          **input.merge(keyword_input)
        )
        if result.success?
          payload = operation == :catalogue ? PermissionCataloguePresenter.render(result.payload) : result.payload
          return render(json: payload, status:)
        end

        status_code = result.error_code == "invalid_permission_settings_input" ?
          :unprocessable_content : :forbidden
        render_api_error(
          code: result.error_code,
          message: "Không thể hoàn tất yêu cầu cài đặt quyền.",
          status: status_code
        )
      end

      def revision_input
        {
          name: params[:name],
          description: params[:description],
          capability_codes: params[:capability_codes],
          report_grants: params[:report_grants]
        }
      end

      def require_owner_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(
          code: "invalid_request",
          message: "Không thể xác minh yêu cầu của chủ sở hữu.",
          status: :unprocessable_content
        )
      end
    end
  end
end
