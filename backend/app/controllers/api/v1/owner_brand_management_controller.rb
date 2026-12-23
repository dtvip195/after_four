module Api
  module V1
    class OwnerBrandManagementController < BaseController
      include OwnerSessionAuthentication

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :authenticate_owner!
      before_action :require_owner_same_origin!, only: %i[
        create_branch update_branch transition_branch create_account transition_account
        create_employee update_employee
      ]
      before_action :verify_owner_csrf!, only: %i[
        create_branch update_branch transition_branch create_account transition_account
        create_employee update_employee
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
        version = expected_version
        return unless version

        render_result(branches.call(
          operation: :transition_branch,
          context: current_owner_context,
          id: params[:id],
          status: params[:status],
          expected_version: version
        ))
      end

      def update_branch
        version = expected_version
        return unless version

        render_result(branches.call(
          operation: :update_branch,
          context: current_owner_context,
          id: params[:id],
          name: params[:name],
          timezone_name: params[:timezone_name],
          expected_version: version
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
        version = expected_version
        return unless version

        render_result(accounts.call(
          operation: :transition_account,
          context: current_owner_context,
          id: params[:id],
          status: params[:status],
          expected_version: version
        ))
      end

      def list_employees
        render_employee_result(employees.call(operation: :list_employees, context: current_owner_context))
      end

      def create_employee
        render_employee_result(
          employees.call(
            operation: :create_employee,
            context: current_owner_context,
            employee_code: params[:employee_code],
            display_name: params[:display_name],
            phone: params[:phone],
            national_id: params[:national_id],
            date_of_birth: params[:date_of_birth],
            gender: params[:gender],
            address: params[:address],
            province_city: params[:province_city],
            district: params[:district],
            ward: params[:ward],
            note: params[:note],
            employee_type: params[:employee_type],
            status: params[:status],
            password: params[:password],
            password_confirmation: params[:password_confirmation],
            assignments: params[:assignments]
          ),
          status: :created
        )
      end

      def update_employee
        version = expected_version
        return unless version

        render_employee_result(
          employees.call(
            operation: :update_employee,
            context: current_owner_context,
            id: params[:id],
            expected_version: version,
            employee_code: params[:employee_code],
            display_name: params[:display_name],
            phone: params[:phone],
            national_id: params[:national_id],
            date_of_birth: params[:date_of_birth],
            gender: params[:gender],
            address: params[:address],
            province_city: params[:province_city],
            district: params[:district],
            ward: params[:ward],
            note: params[:note],
            employee_type: params[:employee_type],
            status: params[:status],
            assignments: params[:assignments]
          )
        )
      end

      private

      def branches
        OwnerBrandManagementComposition.branches
      end

      def accounts
        OwnerBrandManagementComposition.workforce_accounts
      end

      def employees
        OwnerBrandManagementComposition.employees
      end

      def render_result(result, status: :ok)
        return render(json: result.payload, status:) if result.success?

        render_api_error(
          code: result.error_code,
          message: "Không thể hoàn tất yêu cầu quản lý thương hiệu.",
          status: { "invalid_input" => :unprocessable_content, "conflict" => :conflict }
            .fetch(result.error_code, :forbidden)
        )
      end

      def expected_version
        value = request.headers["If-Match"]&.match(/\A"v(0|[1-9]\d*)"\z/)&.[](1)
        unless value
          render_api_error(
            code: "invalid_input",
            message: "Thông tin phiên bản không hợp lệ.",
            status: :unprocessable_content
          )
          return
        end

        value.to_i
      end

      def require_owner_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(
          code: "invalid_request",
          message: "Không thể xác minh yêu cầu của chủ sở hữu.",
          status: :unprocessable_content
        )
      end

      def render_employee_result(result, status: :ok)
        return render(json: result.payload, status:) if result.success?

        error_code = result.error_code
        render_api_error(
          code: error_code,
          message: I18n.t("workforce.errors.#{error_code}", default: "Không thể hoàn tất quản lý nhân sự."),
          status: {
            "employee_invalid_input" => :unprocessable_content,
            "employee_invalid_transition" => :unprocessable_content,
            "employee_conflict" => :conflict
          }.fetch(error_code, :forbidden)
        )
      end
    end
  end
end
