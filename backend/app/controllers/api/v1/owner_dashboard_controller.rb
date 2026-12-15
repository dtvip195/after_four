module Api
  module V1
    class OwnerDashboardController < BaseController
      include OwnerSessionAuthentication

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :authenticate_owner!

      def show
        result = OwnerDashboardComposition.call(context: current_owner_context)
        return render(json: result.payload) if result.success?

        render_api_error(
          code: result.error_code,
          message: I18n.t("owner_dashboard.errors.load_failed"),
          status: :service_unavailable,
          retryable: true
        )
      end
    end
  end
end
