module Api
  module V1
    class CatalogContextsController < BaseController
      include IdentitySessionAuthentication
      include CatalogAdministrationAuthorization

      before_action :authenticate_identity_session!

      def index
        return unless authorize_catalog_administration!(operation: :catalog_read)

        result = CatalogContextDirectoryComposition.read(
          identity_authorization: current_catalog_identity_authorization,
          context: current_authorization_context
        )
        return render_resource_not_found if result.not_found?
        return render_service_unavailable if result.unavailable?
        return render_internal_error unless result.found?

        directory = result.directory
        render_api_success(
          data: {
            type: "catalog_context_directory",
            id: directory.id,
            attributes: {
              brand_name: directory.name,
              brands: directory.brands.map do |brand|
                {
                  id: brand.id,
                  name: brand.name,
                  branches: brand.branches.map do |branch|
                    { id: branch.id, name: branch.name, timezone_name: branch.timezone_name }
                  end
                }
              end
            }
          }
        )
      end

      private

      def render_resource_not_found
        render_api_error(
          code: "resource_not_found",
          message: "Không tìm thấy dữ liệu yêu cầu.",
          status: :not_found
        )
      end

      def render_service_unavailable
        render_api_error(
          code: "service_unavailable",
          message: "Dịch vụ tạm thời chưa sẵn sàng.",
          status: :service_unavailable,
          retryable: true
        )
      end

      def render_internal_error
        render_api_error(
          code: "internal_error",
          message: "Đã xảy ra lỗi hệ thống.",
          status: :internal_server_error
        )
      end
    end
  end
end
