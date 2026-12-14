module Api
  module V1
    class PosCatalogContextsController < BaseController
      include IdentitySessionAuthentication

      before_action :authenticate_identity_session!

      rescue_from Catalog::Application::Errors::ResourceNotFound, with: :render_resource_not_found
      rescue_from Catalog::Application::Errors::UnauthorizedAdministration, with: :render_forbidden
      rescue_from Identity::Application::Errors::UnexpectedFailure, with: :render_service_unavailable

      def index
        result = PosCatalogContextComposition.read(context: current_authorization_context)
        directory = result.directory
        render_api_success(
          data: {
            type: "pos_catalog_context_directory",
            id: directory.fetch(:id),
            attributes: {
              organization_name: directory.fetch(:name),
              brands: directory.fetch(:brands).map do |brand|
                {
                  id: brand.fetch(:id),
                  name: brand.fetch(:name),
                  branches: brand.fetch(:branches).map do |branch|
                    {
                      id: branch.id,
                      name: branch.name,
                      timezone_name: branch.timezone_name,
                      capabilities: result.capabilities_by_branch.fetch(branch.id)
                    }
                  end
                }
              end
            }
          }
        )
      end

      private

      def render_resource_not_found(_error = nil)
        render_api_error(
          code: "resource_not_found",
          message: "Không tìm thấy Branch POS được ủy quyền.",
          status: :not_found
        )
      end

      def render_forbidden(_error = nil)
        render_api_error(
          code: "forbidden",
          message: "Bạn không có quyền đọc POS Catalog.",
          status: :forbidden
        )
      end

      def render_service_unavailable(_error = nil)
        render_api_error(
          code: "service_unavailable",
          message: "Dịch vụ tạm thời chưa sẵn sàng.",
          status: :service_unavailable,
          retryable: true
        )
      end
    end
  end
end
