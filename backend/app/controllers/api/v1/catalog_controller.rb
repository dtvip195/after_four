module Api
  module V1
    class CatalogController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, only: :quote
      before_action :verify_identity_csrf!, only: :quote

      rescue_from Catalog::Application::Errors::ResourceNotFound, with: :render_resource_not_found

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

      def menu
        branch_reference = authorized_branch_reference
        return unless branch_reference

        page_request = commercial_menu_page_request(branch_reference.value)
        return unless page_request
        result = CatalogCommercialReadComposition.menu(
          scope: CatalogCommercialReadComposition.scope_for(
            business_authorization: current_business_authorization
          ),
          page_request:,
          at: Time.now.utc
        )
        return render_resource_not_found if result.not_found?
        return render_service_unavailable if result.unavailable?
        return render_menu_snapshot_changed if result.snapshot_changed?
        return render_internal_error unless result.found?

        next_cursor = commercial_menu_cursor_codec.encode(
          cursor: result.page.next_cursor,
          organization_id: current_business_authorization.organization_id,
          branch_id: branch_reference.value
        )
        render_api_success(
          data: BranchCommercialMenuPresenter.render(
            page: result.page,
            branch_id: branch_reference.value
          ),
          meta: {
            page: {
              limit: result.page.limit,
              next_cursor:,
              has_more: !next_cursor.nil?
            }
          }
        )
      end

      def quote
        branch_reference = authorized_branch_reference
        return unless branch_reference

        input = commercial_quote_input
        return unless input
        result = CatalogCommercialReadComposition.quote(
          scope: CatalogCommercialReadComposition.scope_for(
            business_authorization: current_business_authorization
          ),
          variant_reference: input.fetch(:variant_reference),
          selections: input.fetch(:selections),
          at: Time.now.utc
        )
        return render_resource_not_found if result.not_found?
        return render_service_unavailable if result.unavailable?
        return render_invalid_quote unless result.found?

        render_api_success(data: CommercialQuotePresenter.render(result.quote))
      end

      private

      def authorized_branch_reference
        branch_reference = identity_branch_reference(params[:branch_id])
        return render_resource_not_found unless branch_reference
        return branch_reference if authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::CATALOG_MENU_READ,
          branch_reference:,
          resource_branch_reference: branch_reference
        )

        nil
      end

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

      def commercial_menu_page_request(branch_id)
        return render_invalid_filter if %i[cursor limit offset filter].any? { |key| params.key?(key) }

        page = nested_query_params(:page, %w[after limit])
        return render_invalid_filter unless page
        limit = if page[:limit].nil?
          Catalog::Application::Contracts::BranchCommercialMenuPageRequest::DEFAULT_LIMIT
        else
          Integer(page[:limit], exception: false)
        end
        maximum = Catalog::Application::Contracts::BranchCommercialMenuPageRequest::MAX_LIMIT
        return render_invalid_filter unless limit&.between?(1, maximum)

        cursor = if page[:after].nil?
          nil
        else
          commercial_menu_cursor_codec.decode(
            token: page[:after],
            organization_id: current_business_authorization.organization_id,
            branch_id:
          )
        end
        Catalog::Application::Contracts::BranchCommercialMenuPageRequest.new(cursor:, limit:)
      rescue ArgumentError
        render_invalid_filter
      rescue CommercialMenuCursorCodec::InvalidCursor
        render_invalid_cursor
        nil
      end

      def commercial_quote_input
        data = params[:data]
        return render_invalid_quote unless data.is_a?(ActionController::Parameters)
        return render_invalid_quote unless (data.keys - %w[variant_id selections]).empty?
        return render_invalid_quote unless data[:variant_id].is_a?(String)

        selections = data[:selections]
        selections = ActionController::Parameters.new if selections.nil?
        return render_invalid_quote unless selections.is_a?(ActionController::Parameters)
        normalized = selections.to_unsafe_h.each_with_object({}) do |(group_id, option_ids), result|
          return render_invalid_quote unless option_ids.is_a?(Array) && option_ids.all? { |id| id.is_a?(String) }

          result[group_id] = option_ids
        end
        {
          variant_reference: Catalog::Application::Contracts::VariantReference.new(data[:variant_id]),
          selections: normalized
        }
      rescue ArgumentError
        render_invalid_quote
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

      def commercial_menu_cursor_codec
        @commercial_menu_cursor_codec ||= CommercialMenuCursorCodec.new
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

      def render_invalid_quote
        render_api_error(
          code: "invalid_quote",
          message: "Yêu cầu báo giá thương mại không hợp lệ.",
          status: :unprocessable_content
        )
        nil
      end

      def render_menu_snapshot_changed
        render_api_error(
          code: "menu_snapshot_changed",
          message: "Thực đơn đã thay đổi. Vui lòng tải lại từ trang đầu tiên.",
          status: :conflict,
          retryable: true
        )
      end
    end
  end
end
