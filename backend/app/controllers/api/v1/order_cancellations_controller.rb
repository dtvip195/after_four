module Api
  module V1
    class OrderCancellationsController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, except: :show
      before_action :verify_identity_csrf!, except: :show

      rescue_from Orders::Domain::Errors::RuleViolation, with: :render_rule_violation

      def show
        authorization = operational_authorization(:exception_read)
        return unless authorization
        state = service.show(
          authorization: authorization,
          order_id: params[:order_id],
          session_secret: identity_session_database_secret
        )
        render_api_success(data: OrderCancellationCasePresenter.render_state(state))
      end

      def create
        authorization = operational_authorization(:cancel_request)
        return unless authorization
        data = exact_data!(%w[reason])
        snapshot = service.request(
          authorization: authorization,
          order_id: params[:order_id],
          reason: data.fetch("reason"),
          idempotency_key: request.headers["Idempotency-Key"],
          session_secret: identity_session_database_secret
        )
        render_api_success(data: OrderCancellationCasePresenter.render(snapshot), status: :created)
      end

      def approve
        ensure_empty_data!
        authorization = operational_authorization(
          :cancel_approve,
          action_intent: cancellation_intent("approve")
        )
        return unless authorization
        snapshot = service.approve(
          authorization: authorization,
          order_id: params[:order_id],
          case_id: params[:case_id],
          idempotency_key: request.headers["Idempotency-Key"],
          session_secret: identity_session_database_secret
        )
        render_api_success(data: OrderCancellationCasePresenter.render(snapshot), status: :created)
      end

      def close
        ensure_empty_data!
        authorization = operational_authorization(
          :exception_close,
          action_intent: cancellation_intent("close")
        )
        return unless authorization
        snapshot = service.close(
          authorization: authorization,
          order_id: params[:order_id],
          case_id: params[:case_id],
          idempotency_key: request.headers["Idempotency-Key"],
          session_secret: identity_session_database_secret
        )
        render_api_success(data: OrderCancellationCasePresenter.render(snapshot), status: :created)
      end

      private

      def service = OrderCancellationComposition.service

      def operational_authorization(operation, action_intent: nil)
        branch_reference = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        capability = OrderOperationalAuthorizationAdapter::CAPABILITIES.fetch(operation)
        return unless authorize_pos_business!(
          capability: capability,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference,
          action_intent:
        )
        OrderOperationalAuthorizationAdapter.new.call(
          identity_authorization: current_business_authorization,
          operation: operation
        )
      rescue ArgumentError, KeyError
        render_resource_not_found
        nil
      end

      def cancellation_intent(decision)
        Identity::Application::Contracts::BusinessActionIntent.new(
          resource_type: "order_cancellation_case",
          resource_reference: params[:case_id],
          approval_decision: decision,
          attributes: { "order_id" => params[:order_id] }
        )
      end

      def exact_data!(required)
        data = request.request_parameters.fetch("data")
        raise invalid_request unless data.is_a?(Hash) && data.keys.sort == required.sort
        data
      rescue KeyError
        raise invalid_request
      end

      def ensure_empty_data!
        data = request.request_parameters["data"]
        raise invalid_request unless data.nil? || data.empty?
      end

      def invalid_request = Orders::Domain::Errors::RuleViolation.new("invalid_request", "Cancellation request is invalid")

      def render_rule_violation(error)
        status = case error.code
        when "resource_not_found" then :not_found
        when "forbidden" then :forbidden
        when "invalid_request", "reason_required" then :unprocessable_content
        else :conflict
        end
        render_api_error(code: error.code, message: error.message, status: status, details: error.details)
      end
    end
  end
end
