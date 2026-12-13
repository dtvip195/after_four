module Api
  module V1
    class OrderOperationsController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!
      before_action :verify_identity_csrf!

      rescue_from Orders::Application::Ports::OrderRepository::NotFound, with: :render_resource_not_found
      rescue_from Orders::Application::Errors::InvalidDraft, with: :render_invalid_request
      rescue_from Orders::Domain::Errors::RuleViolation, with: :render_rule_violation

      def create
        authorization = order_authorization(:draft_create)
        return unless authorization

        data = permitted_data(
          %i[channel currency_code table_reference], required: true, required_keys: [ :channel ]
        )
        result = OrderingComposition.create_draft_use_case.call(
          authorization: authorization,
          channel: data.fetch(:channel),
          currency_code: data.fetch(:currency_code, "VND"),
          table_reference: data[:table_reference],
          idempotency_key: idempotency_key,
          session_secret: identity_session_database_secret
        )
        render_result(result, status: result.replayed ? :ok : :created)
      end

      def change_table_reference
        authorization = order_authorization(:table_reference_change)
        return unless authorization

        data = permitted_data(
          %i[table_reference reason], required: true, required_keys: [ :table_reference ]
        )
        result = OrderingComposition.change_table_reference_use_case.call(
          authorization: authorization,
          order_id: params[:order_id],
          table_reference: data[:table_reference],
          reason: data[:reason],
          idempotency_key: idempotency_key,
          expected_version: expected_version
        )
        render_result(result)
      end

      def add_item
        authorization = order_authorization(:item_add)
        return unless authorization

        data = permitted_data(
          %i[variant_id selections quantity note],
          required: true,
          required_keys: %i[variant_id quantity]
        )
        result = OrderingComposition.add_item_use_case.call(
          authorization: authorization,
          order_id: params[:order_id],
          variant_id: data.fetch(:variant_id),
          selections: normalize_selections(data.fetch(:selections, {})),
          quantity: data.fetch(:quantity),
          note: data[:note],
          idempotency_key: idempotency_key,
          expected_version: expected_version,
          session_secret: identity_session_database_secret
        )
        render_result(result, status: result.replayed ? :ok : :created)
      end

      def change_item_quantity
        authorization = order_authorization(:item_update)
        return unless authorization

        data = permitted_data([ :quantity ], required: true, required_keys: [ :quantity ])
        result = OrderingComposition.change_item_quantity_use_case.call(
          authorization: authorization,
          order_id: params[:order_id],
          item_id: params[:id],
          quantity: data.fetch(:quantity),
          idempotency_key: idempotency_key,
          expected_version: expected_version,
          session_secret: identity_session_database_secret
        )
        render_result(result)
      end

      def remove_item
        authorization = order_authorization(:item_remove)
        return unless authorization
        ensure_empty_data!

        result = OrderingComposition.remove_item_use_case.call(
          authorization: authorization,
          order_id: params[:order_id],
          item_id: params[:id],
          idempotency_key: idempotency_key,
          expected_version: expected_version,
          session_secret: identity_session_database_secret
        )
        render_result(result)
      end

      def reprice
        authorization = order_authorization(:draft_reprice)
        return unless authorization
        ensure_empty_data!

        result = OrderingComposition.reprice_draft_use_case.call(
          authorization: authorization,
          order_id: params[:order_id],
          idempotency_key: idempotency_key,
          expected_version: expected_version,
          session_secret: identity_session_database_secret
        )
        render_result(result, meta: { changed_item_ids: result.changed_item_ids })
      end

      def confirm
        authorization = order_authorization(:confirm)
        return unless authorization
        ensure_empty_data!

        result = OrderingComposition.confirm_use_case.call(
          authorization: authorization,
          order_id: params[:order_id],
          idempotency_key: idempotency_key,
          expected_version: expected_version,
          session_secret: identity_session_database_secret
        )
        render_result(result, meta: { payment_reference: result.payment_reference })
      end

      private

      def order_authorization(operation)
        branch_reference = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        capability = OrderingCommandAuthorizationAdapter::CAPABILITIES.fetch(operation)
        return unless authorize_pos_business!(
          capability: capability,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference
        )

        OrderingCommandAuthorizationAdapter.new.call(
          identity_authorization: current_business_authorization,
          operation: operation
        )
      rescue ArgumentError, KeyError
        render_resource_not_found
        nil
      end

      def render_result(result, status: :ok, meta: {})
        response.set_header("ETag", %Q("v#{result.order.lock_version}"))
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(
          data: OrderOperationPresenter.render(result.order),
          meta: meta,
          status: status
        )
      end

      def permitted_data(keys, required:, required_keys: [])
        value = params[:data]
        raise invalid_request if required && !value.is_a?(ActionController::Parameters)
        return {} unless value.is_a?(ActionController::Parameters)
        raise invalid_request unless (value.keys.map(&:to_sym) - keys).empty?
        raise invalid_request unless required_keys.all? { |key| value.key?(key) }

        value.to_unsafe_h.symbolize_keys
      end

      def ensure_empty_data!
        value = params[:data]
        return if value.nil? || (value.respond_to?(:empty?) && value.empty?)

        raise invalid_request
      end

      def normalize_selections(value)
        return value.to_unsafe_h if value.is_a?(ActionController::Parameters)
        return value if value.is_a?(Hash)

        raise invalid_request
      end

      def idempotency_key
        value = request.headers["Idempotency-Key"]
        return value if value.is_a?(String) && value.length.between?(16, 200) && value.match?(/\A[\x21-\x7E]+\z/)

        raise invalid_request
      end

      def expected_version
        raw = request.headers["If-Match"]
        match = raw&.match(/\A"v(0|[1-9]\d*)"\z/)
        return match[1].to_i if match

        raise invalid_request
      end

      def invalid_request
        Orders::Domain::Errors::RuleViolation.new("invalid_request", "Order operation request is invalid")
      end

      def render_rule_violation(error)
        status = case error.code
        when "resource_not_found" then :not_found
        when "forbidden" then :forbidden
        when "service_unavailable" then :service_unavailable
        when "invalid_request", "invalid_quantity", "invalid_note", "empty_order", "product_unavailable",
          "invalid_table_reference", "reason_required"
          :unprocessable_content
        else :conflict
        end
        render_api_error(
          code: error.code,
          message: error.message,
          status: status,
          details: error.details,
          retryable: error.code == "service_unavailable"
        )
      end

      def render_invalid_request(_error)
        render_rule_violation(invalid_request)
      end
    end
  end
end
