module Api
  module V1
    class PaymentOperationsController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!
      before_action :verify_identity_csrf!

      rescue_from Orders::Application::Ports::OrderRepository::NotFound, with: :render_resource_not_found
      rescue_from DomainError, with: :render_domain_error
      rescue_from Payments::Domain::Errors::RuleViolation, with: :render_rule_violation
      rescue_from Payments::Application::Ports::SettlementTransitionBoundary::RuntimeSecurityControlFailure,
        with: :render_security_control_failure

      def confirm_cash
        authorization = cash_authorization
        return unless authorization
        ensure_empty_data!

        result = PaymentComposition.confirm_cash(
          order_id: params[:order_id],
          actor_id: authorization.actor_id,
          idempotency_key: idempotency_key,
          authorization: authorization,
          session_secret: identity_session_database_secret
        )
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(
          data: PaymentOperationPresenter.render(result),
          status: result.replayed ? :ok : :created
        )
      end

      private

      def cash_authorization
        branch_reference = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::PAYMENTS_CASH_CONFIRM,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference
        )

        PaymentCommandAuthorizationAdapter.new.call(
          identity_authorization: current_business_authorization
        )
      rescue ArgumentError
        render_resource_not_found
        nil
      end

      def ensure_empty_data!
        request_parameters = request.request_parameters
        wrapper = request_parameters[controller_name.singularize]
        return if request_parameters.empty? ||
          (request_parameters.keys == [ controller_name.singularize ] && wrapper == {})

        raise invalid_request
      end

      def idempotency_key
        value = request.headers["Idempotency-Key"]
        return value if value.is_a?(String) && value.length.between?(16, 200) &&
          value.match?(/\A[\x21-\x7E]+\z/)

        raise invalid_request
      end

      def invalid_request
        Payments::Domain::Errors::RuleViolation.new(
          "invalid_request", "Payment operation request is invalid"
        )
      end

      def render_rule_violation(error)
        render_payment_error(error.code, error.message, error.details)
      end

      def render_domain_error(error)
        render_payment_error(error.code, error.message, error.details)
      end

      def render_security_control_failure
        render_payment_error(
          "service_unavailable",
          "Payment settlement security controls are unavailable",
          nil
        )
      end

      def render_payment_error(code, message, details)
        status = case code
        when "resource_not_found" then :not_found
        when "forbidden" then :forbidden
        when "invalid_request", "payment_amount_invalid" then :unprocessable_content
        when "service_unavailable" then :service_unavailable
        else :conflict
        end
        render_api_error(
          code: code,
          message: message,
          status: status,
          details: details,
          retryable: code == "service_unavailable"
        )
      end
    end
  end
end
