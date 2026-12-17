module Api
  module V1
    class OrdersController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!

      def index
        branch_reference = identity_branch_reference(params[:branch_id])
        return render_resource_not_found unless branch_reference
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::ORDERS_READ,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference,
          require_order_read_scope: true
        )

        page_request = order_page_request(branch_reference.value)
        return unless page_request

        result = OrderingComposition.orders_read_query.call(
          branch_reference: Orders::Application::Contracts::BranchReference.new(branch_reference.value),
          page_request: page_request,
          read_scope: current_order_read_scope
        )
        if result.found?
          next_cursor = order_cursor_codec.encode(
            cursor: result.page.next_cursor,
            branch_id: branch_reference.value,
            status: page_request.status
          )
          return render_api_success(
            data: OrderPresenter.render_collection(result.page),
            meta: {
              page: {
                limit: result.page.limit,
                next_cursor: next_cursor,
                has_more: !next_cursor.nil?
              }
            }
          )
        end
        return render_service_unavailable if result.unavailable?

        render_internal_error
      rescue Orders::Application::Errors::UnexpectedFailure
        render_internal_error
      end

      def show
        branch_reference = identity_branch_reference(params[:branch_id])
        order_reference = order_reference(params[:id])
        return render_resource_not_found unless branch_reference && order_reference
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::ORDERS_READ,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference,
          require_order_read_scope: true
        )

        result = OrderingComposition.order_read_query.call(
          branch_reference: Orders::Application::Contracts::BranchReference.new(branch_reference.value),
          order_reference: order_reference,
          read_scope: current_order_read_scope
        )
        return render_api_success(data: OrderPresenter.render(result.order)) if result.found?
        return render_resource_not_found if result.not_found? || result.invalid?
        return render_service_unavailable if result.unavailable?

        render_internal_error
      rescue Orders::Application::Errors::UnexpectedFailure
        render_internal_error
      end

      private

      def identity_branch_reference(value)
        Identity::Application::Contracts::IdentityBranchReference.new(value)
      rescue ArgumentError
        nil
      end

      def order_reference(value)
        Orders::Application::Contracts::OrderReference.new(value)
      rescue ArgumentError
        nil
      end

      def order_page_request(branch_id)
        return render_invalid_filter if %i[cursor limit status offset].any? { |key| params.key?(key) }

        page = nested_query_params(:page, %w[after limit])
        return render_invalid_filter unless page
        filter = nested_query_params(:filter, %w[status])
        return render_invalid_filter unless filter

        status = filter[:status].presence
        limit = if page[:limit].nil?
          Orders::Application::Contracts::OrderPageRequest::DEFAULT_LIMIT
        else
          Integer(page[:limit], exception: false)
        end
        return render_invalid_filter unless limit&.between?(1, Orders::Application::Contracts::OrderPageRequest::MAX_LIMIT)

        cursor = if page[:after].nil?
          nil
        else
          order_cursor_codec.decode(token: page[:after], branch_id: branch_id, status: status)
        end
        Orders::Application::Contracts::OrderPageRequest.new(
          cursor: cursor,
          limit: limit,
          status: status
        )
      rescue ArgumentError
        render_invalid_filter
      rescue OrderCursorCodec::InvalidCursor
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

      def order_cursor_codec
        @order_cursor_codec ||= OrderCursorCodec.new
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
