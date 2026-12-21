module Api
  module V1
    class PreparationTicketsController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!

      def index
        branch_reference = identity_branch_reference(params[:branch_id])
        return render_resource_not_found unless branch_reference
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::PREPARATION_WORK_READ,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference,
          require_order_read_scope: true
        )

        page_request = preparation_ticket_page_request(branch_reference.value)
        return unless page_request

        result = PreparationComposition.preparation_tickets_query.call(
          branch_reference: Preparation::Application::Contracts::BranchReference.new(branch_reference.value),
          page_request: page_request,
          visibility_scope: preparation_order_visibility_scope
        )
        if result.found?
          next_cursor = cursor_codec.encode(
            cursor: result.page.next_cursor,
            branch_id: branch_reference.value,
            status: page_request.status
          )
          return render_api_success(
            data: PreparationTicketPresenter.render_collection(result.page),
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
      rescue Preparation::Application::Errors::UnexpectedFailure
        render_internal_error
      end

      def show
        branch_reference = identity_branch_reference(params[:branch_id])
        ticket_reference = preparation_ticket_reference(params[:id])
        return render_resource_not_found unless branch_reference && ticket_reference
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::PREPARATION_WORK_READ,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference,
          require_order_read_scope: true
        )

        result = PreparationComposition.preparation_ticket_query.call(
          branch_reference: Preparation::Application::Contracts::BranchReference.new(branch_reference.value),
          ticket_reference: ticket_reference,
          visibility_scope: preparation_order_visibility_scope
        )
        if result.found?
          response.set_header("ETag", PreparationTicketPresenter.etag(result.ticket))
          return render_api_success(data: PreparationTicketPresenter.render(result.ticket))
        end
        return render_resource_not_found if result.not_found? || result.invalid?
        return render_service_unavailable if result.unavailable?

        render_internal_error
      rescue Preparation::Application::Errors::UnexpectedFailure
        render_internal_error
      end

      private

      def preparation_order_visibility_scope
        PreparationOrderVisibilityScopeAdapter.new.call(read_scope: current_order_read_scope)
      end

      def identity_branch_reference(value)
        Identity::Application::Contracts::IdentityBranchReference.new(value)
      rescue ArgumentError
        nil
      end

      def preparation_ticket_reference(value)
        Preparation::Application::Contracts::PreparationTicketReference.new(value)
      rescue ArgumentError
        nil
      end

      def preparation_ticket_page_request(branch_id)
        return render_invalid_filter if %i[cursor limit status offset].any? { |key| params.key?(key) }

        page = nested_query_params(:page, %w[after limit])
        return render_invalid_filter unless page
        filter = nested_query_params(:filter, %w[status updated_since])
        return render_invalid_filter unless filter

        status = normalize_status(filter[:status])
        return render_invalid_filter if filter[:status].present? && status.nil?
        updated_since = normalize_updated_since(filter[:updated_since])
        return render_invalid_filter if filter[:updated_since].present? && updated_since.nil?
        limit = if page[:limit].nil?
          Preparation::Application::Contracts::PreparationTicketPageRequest::DEFAULT_LIMIT
        else
          Integer(page[:limit], exception: false)
        end
        unless limit&.between?(
          1,
          Preparation::Application::Contracts::PreparationTicketPageRequest::MAX_LIMIT
        )
          return render_invalid_filter
        end

        cursor = if page[:after].nil?
          nil
        else
          cursor_codec.decode(token: page[:after], branch_id: branch_id, status: status)
        end
        Preparation::Application::Contracts::PreparationTicketPageRequest.new(
          cursor: cursor,
          limit: limit,
          status: status,
          updated_since: updated_since
        )
      rescue ArgumentError
        render_invalid_filter
      rescue PreparationTicketCursorCodec::InvalidCursor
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

      def normalize_status(value)
        return if value.blank?
        return unless value.is_a?(String)

        normalized = value.strip.downcase
        return unless Preparation::Domain::Aggregates::PreparationTicket::STATUSES.include?(normalized)

        normalized
      end

      def normalize_updated_since(value)
        return if value.blank? || !value.is_a?(String)

        Time.iso8601(value)
      rescue ArgumentError
        nil
      end

      def cursor_codec
        @cursor_codec ||= PreparationTicketCursorCodec.new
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
