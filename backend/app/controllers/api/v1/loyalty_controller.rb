module Api
  module V1
    class LoyaltyController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, except: :show
      before_action :verify_identity_csrf!, except: :show

      rescue_from Loyalty::Domain::Errors::RuleViolation, with: :render_rule_violation
      rescue_from Customers::Domain::Errors::RuleViolation, with: :render_rule_violation

      def show
        authorization = loyalty_authorization(:read)
        return unless authorization
        render_api_success(data: service.loyalty(
          authorization: authorization, customer_id: params[:id]
        ).data)
      end

      def redeem
        data = exact_data!(%w[customer_id points])
        authorization = loyalty_authorization(:redeem)
        return unless authorization
        result = service.redeem(
          authorization: authorization,
          customer_id: data.fetch("customer_id"),
          order_id: params[:order_id],
          points: data.fetch("points"),
          expected_version: expected_version,
          idempotency_key: idempotency_key
        )
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(data: {
          type: "loyalty_redemption",
          id: result.data.fetch(:id),
          attributes: result.data.except(:id, :order).merge(
            order: OrderOperationPresenter.render(result.data.fetch(:order))
          )
        }, status: result.replayed ? :ok : :created)
      end

      def request_adjustment
        data = exact_data!(%w[points_delta reason])
        authorization = loyalty_authorization(:adjust_request)
        return unless authorization
        result = service.request_adjustment(
          authorization: authorization,
          customer_id: params[:id],
          points_delta: data.fetch("points_delta"),
          reason: data.fetch("reason"),
          idempotency_key: idempotency_key
        )
        render_resource(result, "loyalty_adjustment_request", :created)
      end

      def decide_adjustment
        data = exact_data!(%w[decision])
        intent = Identity::Application::Contracts::BusinessActionIntent.new(
          resource_type: "loyalty_adjustment_request",
          resource_reference: params[:id],
          approval_decision: data.fetch("decision"),
          attributes: data
        )
        authorization = loyalty_authorization(:adjust_approve, action_intent: intent)
        return unless authorization
        result = service.decide_adjustment(
          authorization: authorization,
          request_id: params[:id],
          decision: data.fetch("decision"),
          expected_version: expected_version,
          idempotency_key: idempotency_key
        )
        render_resource(result, "loyalty_adjustment_request", :ok)
      end

      private

      def service = CustomerLoyaltyComposition.operations

      def loyalty_authorization(operation, action_intent: nil)
        branch = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        capability = LoyaltyAuthorizationAdapter::CAPABILITIES.fetch(operation)
        return unless authorize_pos_business!(
          capability: capability,
          branch_reference: branch,
          resource_branch_reference: branch,
          action_intent: action_intent
        )
        LoyaltyAuthorizationAdapter.new.call(
          identity_authorization: current_business_authorization, operation: operation
        )
      rescue ArgumentError, KeyError
        render_resource_not_found
        nil
      end

      def exact_data!(required)
        data = request.request_parameters.fetch("data")
        value = data.respond_to?(:to_unsafe_h) ? data.to_unsafe_h : data
        raise invalid_request unless value.is_a?(Hash) && value.keys.sort == required.sort
        value
      rescue KeyError
        raise invalid_request
      end

      def idempotency_key = request.headers["Idempotency-Key"]

      def expected_version
        match = request.headers["If-Match"]&.match(/\A"v(0|[1-9]\d*)"\z/)
        raise invalid_request unless match
        match[1].to_i
      end

      def render_resource(result, type, status)
        data = result.data
        response.set_header("ETag", %Q("v#{data[:version]}")) if data.key?(:version)
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(
          data: { type: type, id: data.fetch(:id), attributes: data.except(:id) },
          status: result.replayed ? :ok : status
        )
      end

      def invalid_request
        Loyalty::Domain::Errors::RuleViolation.new("invalid_request", "Yêu cầu Loyalty không hợp lệ.")
      end

      def render_rule_violation(error)
        status = case error.code
        when "resource_not_found" then :not_found
        when "forbidden" then :forbidden
        when "invalid_request" then :unprocessable_content
        else :conflict
        end
        render_api_error(code: error.code, message: error.message, status: status,
          details: error.details, retryable: error.code == "concurrent_modification")
      end
    end
  end
end
