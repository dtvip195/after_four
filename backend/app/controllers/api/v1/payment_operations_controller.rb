module Api
  module V1
    class PaymentOperationsController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, except: %i[activity recovery]
      before_action :verify_identity_csrf!, except: %i[activity recovery]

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

      def record_customer_claim
        record_reconciliation_evidence(
          source_type: "customer_claim",
          capability: Identity::Domain::ValueObjects::PosCapability::PAYMENTS_EVIDENCE_SUBMIT
        )
      end

      def record_bank_observation
        record_reconciliation_evidence(
          source_type: "bank_observation",
          capability: Identity::Domain::ValueObjects::PosCapability::PAYMENTS_BANK_OBSERVE
        )
      end

      def approve_reconciliation
        capability = Identity::Domain::ValueObjects::PosCapability::PAYMENTS_RECONCILIATION_APPROVE
        ensure_empty_data!
        authorization = financial_authorization(
          capability,
          action_intent: payment_intent(
            resource_type: "payment_reconciliation_case",
            resource_reference: params[:case_id],
            decision: "approve",
            attributes: { "order_id" => params[:order_id] }
          )
        )
        return unless authorization

        result = PaymentComposition.approve_reconciliation(
          case_id: params[:case_id],
          order_id: params[:order_id],
          idempotency_key: idempotency_key,
          authorization: authorization,
          session_secret: identity_session_database_secret
        )
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(
          data: PaymentOperationPresenter.render_reconciliation_approval(result),
          status: result.replayed ? :ok : :created
        )
      end

      def reject_reconciliation
        decide_reconciliation("rejected")
      end

      def reopen_reconciliation
        decide_reconciliation("reopened")
      end

      def request_refund
        authorization = financial_authorization(
          Identity::Domain::ValueObjects::PosCapability::PAYMENTS_REFUND_REQUEST
        )
        return unless authorization

        result = PaymentComposition.request_refund(
          order_id: params[:order_id],
          amount: refund_request_attributes.fetch("amount"),
          idempotency_key: idempotency_key,
          authorization: authorization,
          session_secret: identity_session_database_secret
        )
        render_refund_result(result)
      rescue KeyError
        raise invalid_request
      end

      def approve_refund
        ensure_empty_data!
        authorization = financial_authorization(
          Identity::Domain::ValueObjects::PosCapability::PAYMENTS_REFUND_APPROVE,
          action_intent: payment_intent(
            resource_type: "payment_refund",
            resource_reference: params[:refund_id],
            decision: "approve",
            attributes: { "order_id" => params[:order_id] }
          )
        )
        return unless authorization

        result = PaymentComposition.approve_refund(
          refund_id: params[:refund_id],
          order_id: params[:order_id],
          idempotency_key: idempotency_key,
          authorization: authorization,
          session_secret: identity_session_database_secret
        )
        render_refund_result(result)
      end

      def execute_refund
        execute_refund_operation(execution_attributes)
      end

      def fail_refund_execution
        attributes = execution_failure_attributes
        execute_refund_operation({ "failure_reason" => attributes.fetch("reason_code") })
      end

      def activity
        authorization = financial_authorization(
          Identity::Domain::ValueObjects::PosCapability::PAYMENTS_REVIEW_READ
        )
        return unless authorization

        page_request = payment_activity_page_request
        return unless page_request
        page = PaymentComposition.list_activity(
          order_id: params[:order_id],
          page_request: page_request,
          authorization: authorization,
          session_secret: identity_session_database_secret
        )
        next_cursor = payment_activity_cursor_codec.encode(
          cursor: page.next_cursor,
          branch_id: params[:branch_id],
          order_id: params[:order_id]
        )
        render_api_success(
          data: PaymentActivityPresenter.render_collection(page),
          meta: {
            page: {
              limit: page.limit,
              next_cursor: next_cursor,
              has_more: !next_cursor.nil?
            }
          }
        )
      end

      def recovery
        authorization = financial_authorization(
          Identity::Domain::ValueObjects::PosCapability::PAYMENTS_REVIEW_READ
        )
        return unless authorization

        snapshot = PaymentComposition.recover_operations(
          order_id: params[:order_id],
          authorization: authorization,
          session_secret: identity_session_database_secret
        )
        render_api_success(data: PaymentRecoveryPresenter.render(snapshot))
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

      def record_reconciliation_evidence(source_type:, capability:)
        attributes = evidence_attributes
        action_intent = if source_type == "bank_observation"
          payment_intent(
            resource_type: "order_payment",
            resource_reference: params[:order_id],
            decision: "observe",
            attributes:
          )
        end
        authorization = financial_authorization(capability, action_intent:)
        return unless authorization

        result = PaymentComposition.record_reconciliation_evidence(
          source_type: source_type,
          order_id: params[:order_id],
          amount: attributes.fetch("amount"),
          currency_code: attributes.fetch("currency_code"),
          external_reference: attributes.fetch("external_reference"),
          evidence_digest: attributes.fetch("evidence_digest"),
          observed_at: Time.iso8601(attributes.fetch("observed_at")),
          idempotency_key: idempotency_key,
          authorization: authorization,
          session_secret: identity_session_database_secret
        )
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(
          data: PaymentOperationPresenter.render_reconciliation(result.reconciliation_case),
          status: result.replayed ? :ok : :created
        )
      rescue KeyError, ArgumentError
        raise invalid_request
      end

      def financial_authorization(capability, action_intent: nil)
        branch_reference = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        return unless authorize_pos_business!(
          capability: capability,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference,
          action_intent:
        )

        PaymentFinancialAuthorizationAdapter.new(capability: capability).call(
          identity_authorization: current_business_authorization
        )
      rescue ArgumentError
        render_resource_not_found
        nil
      end

      def decide_reconciliation(decision)
        capability = Identity::Domain::ValueObjects::PosCapability::PAYMENTS_RECONCILIATION_APPROVE
        attributes = reconciliation_decision_attributes
        authorization = financial_authorization(
          capability,
          action_intent: payment_intent(
            resource_type: "payment_reconciliation_case",
            resource_reference: params[:case_id],
            decision:,
            attributes: { "order_id" => params[:order_id], "reason_code" => attributes.fetch("reason_code") }
          )
        )
        return unless authorization

        result = PaymentComposition.decide_reconciliation(
          decision: decision,
          reason_code: attributes.fetch("reason_code"),
          case_id: params[:case_id],
          order_id: params[:order_id],
          idempotency_key: idempotency_key,
          authorization: authorization,
          session_secret: identity_session_database_secret
        )
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(
          data: PaymentOperationPresenter.render_reconciliation(result.reconciliation_case),
          status: result.replayed ? :ok : :created
        )
      rescue KeyError
        raise invalid_request
      end

      def reconciliation_decision_attributes
        data = request.request_parameters.fetch("data")
        raise invalid_request unless data.is_a?(Hash) && data.keys == [ "reason_code" ]

        data
      end

      def refund_request_attributes
        data = request.request_parameters.fetch("data")
        raise invalid_request unless data.is_a?(Hash) && data.keys == [ "amount" ]

        data
      end

      def execution_attributes
        data = request.request_parameters.fetch("data")
        allowed = %w[evidence_digest external_reference]
        raise invalid_request unless data.is_a?(Hash) && data.keys.all? { |key| allowed.include?(key) }

        data
      rescue KeyError
        raise invalid_request
      end

      def execution_failure_attributes
        data = request.request_parameters.fetch("data")
        raise invalid_request unless data.is_a?(Hash) && data.keys == [ "reason_code" ]

        data
      rescue KeyError
        raise invalid_request
      end

      def execute_refund_operation(attributes)
        decision = attributes.key?("failure_reason") ? "record_failure" : "execute"
        authorization = financial_authorization(
          Identity::Domain::ValueObjects::PosCapability::PAYMENTS_REFUND_EXECUTE,
          action_intent: payment_intent(
            resource_type: "payment_refund",
            resource_reference: params[:refund_id],
            decision:,
            attributes: { "order_id" => params[:order_id] }.merge(attributes)
          )
        )
        return unless authorization

        result = PaymentComposition.execute_refund(
          refund_id: params[:refund_id],
          order_id: params[:order_id],
          idempotency_key: idempotency_key,
          authorization: authorization,
          session_secret: identity_session_database_secret,
          evidence_digest: attributes["evidence_digest"],
          external_reference: attributes["external_reference"],
          failure_reason: attributes["failure_reason"]
        )
        render_refund_result(result)
      end

      def payment_intent(resource_type:, resource_reference:, decision:, attributes:)
        Identity::Application::Contracts::BusinessActionIntent.new(
          resource_type:,
          resource_reference:,
          approval_decision: decision,
          attributes:
        )
      end

      def render_refund_result(result)
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(
          data: PaymentOperationPresenter.render_refund(result.refund),
          status: result.replayed ? :ok : :created
        )
      end

      def payment_activity_page_request
        return render_invalid_activity_filter if %i[cursor limit offset filter].any? { |key| params.key?(key) }

        page = params[:page]
        page = ActionController::Parameters.new if page.nil?
        unless page.is_a?(ActionController::Parameters) && (page.keys - %w[after limit]).empty?
          return render_invalid_activity_filter
        end
        limit = if page[:limit].nil?
          Payments::Application::Contracts::PaymentActivityPageRequest::DEFAULT_LIMIT
        else
          Integer(page[:limit], exception: false)
        end
        unless limit&.between?(
          1, Payments::Application::Contracts::PaymentActivityPageRequest::MAX_LIMIT
        )
          return render_invalid_activity_filter
        end
        cursor = if page[:after].nil?
          nil
        else
          payment_activity_cursor_codec.decode(
            token: page[:after],
            branch_id: params[:branch_id],
            order_id: params[:order_id]
          )
        end
        Payments::Application::Contracts::PaymentActivityPageRequest.new(cursor: cursor, limit: limit)
      rescue PaymentActivityCursorCodec::InvalidCursor
        render_api_error(
          code: "invalid_cursor",
          message: "Vị trí phân trang không hợp lệ.",
          status: :bad_request
        )
        nil
      end

      def payment_activity_cursor_codec
        @payment_activity_cursor_codec ||= PaymentActivityCursorCodec.new
      end

      def render_invalid_activity_filter
        render_api_error(
          code: "invalid_filter",
          message: "Bộ lọc không được hỗ trợ.",
          status: :bad_request
        )
        nil
      end

      def evidence_attributes
        data = request.request_parameters.fetch("data")
        allowed = %w[amount currency_code evidence_digest external_reference observed_at]
        raise invalid_request unless data.is_a?(Hash) && data.keys.sort == allowed

        data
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
        when "invalid_request", "invalid_payment_evidence", "payment_amount_invalid",
          "refund_request_invalid", "refund_execution_evidence_invalid",
          "invalid_reconciliation_decision"
          :unprocessable_content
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
