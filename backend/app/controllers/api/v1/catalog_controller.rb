module Api
  module V1
    class CatalogController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!

      def index
        branch_reference = identity_branch_reference(params[:branch_id])
        return render_resource_not_found unless branch_reference
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::CATALOG_MENU_READ,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference
        )

        page_request = catalog_page_request(branch_reference.value)
        return unless page_request
        result = PosCatalogReadComposition.query.call(
          scope: Catalog::Application::Contracts::BranchCatalogScope.new(
            organization_id: current_business_authorization.organization_id,
            branch_id: current_business_authorization.branch_id
          ),
          page_request: page_request
        )
        if result.found?
          next_cursor = catalog_cursor_codec.encode(
            cursor: result.page.next_cursor,
            branch_id: branch_reference.value,
            category_id: page_request.category_reference&.value
          )
          return render_api_success(
            data: BrandActiveCatalogPresenter.render(
              page: result.page,
              brand_id: result.brand_id,
              branch_id: branch_reference.value
            ),
            meta: {
              page: {
                limit: result.page.limit,
                next_cursor: next_cursor,
                has_more: !next_cursor.nil?
              }
            }
          )
        end
        return render_resource_not_found if result.not_found?
        return render_service_unavailable if result.unavailable?

        render_internal_error
      end

      private

      def identity_branch_reference(value)
        Identity::Application::Contracts::IdentityBranchReference.new(value)
      rescue ArgumentError
        nil
      end

      def catalog_page_request(branch_id)
        return render_invalid_filter if %i[cursor limit category_id offset].any? { |key| params.key?(key) }

        page = nested_query_params(:page, %w[after limit])
        return render_invalid_filter unless page
        filter = nested_query_params(:filter, %w[category_id])
        return render_invalid_filter unless filter

        category = if filter[:category_id].nil?
          nil
        else
          Catalog::Application::Contracts::CategoryReference.new(filter[:category_id])
        end
        limit = if page[:limit].nil?
          Catalog::Application::Contracts::BrandActiveCatalogPageRequest::DEFAULT_LIMIT
        else
          Integer(page[:limit], exception: false)
        end
        return render_invalid_filter unless limit&.between?(
          1,
          Catalog::Application::Contracts::BrandActiveCatalogPageRequest::MAX_LIMIT
        )

        cursor = if page[:after].nil?
          nil
        else
          catalog_cursor_codec.decode(
            token: page[:after],
            branch_id: branch_id,
            category_id: category&.value
          )
        end
        Catalog::Application::Contracts::BrandActiveCatalogPageRequest.new(
          cursor: cursor,
          limit: limit,
          category_reference: category
        )
      rescue ArgumentError
        render_invalid_filter
      rescue CatalogCursorCodec::InvalidCursor
        render_invalid_cursor
        nil
      end

      def nested_query_params(key, allowed_keys)
        value = params[key]
        return ActionController::Parameters.new if value.nil?
        return unless value.is_a?(ActionController::Parameters)
        return unless (value.keys - allowed_keys).empty?

        value
      end

      def catalog_cursor_codec
        @catalog_cursor_codec ||= CatalogCursorCodec.new
      end

      def render_invalid_filter
        render_api_error(
          code: "invalid_filter",
          message: "Bộ lọc không được hỗ trợ.",
          status: :bad_request
        )
        nil
      end

      def render_invalid_cursor
        render_api_error(
          code: "invalid_cursor",
          message: "Vị trí phân trang không hợp lệ.",
          status: :bad_request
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
    end
  end
end
