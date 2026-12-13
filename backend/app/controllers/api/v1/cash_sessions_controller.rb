module Api
  module V1
    class CashSessionsController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, except: :show
      before_action :verify_identity_csrf!, except: :show

      rescue_from CashManagement::Domain::Errors::RuleViolation, with: :render_rule_violation

      def show
        authorization = cash_authorization(:read)
        return unless authorization

        render_api_success(data: CashSessionPresenter.render(service.current(authorization: authorization)))
      end

      def create
        authorization = cash_authorization(:open)
        return unless authorization
        data = exact_data!(required: %w[opening_amount], optional: %w[reason])
        snapshot = service.open(
          authorization: authorization,
          opening_amount: data.fetch("opening_amount"),
          reason: data["reason"],
          idempotency_key: idempotency_key
        )
        render_api_success(data: CashSessionPresenter.render(snapshot), status: :created)
      end

      def count
        authorization = cash_authorization(:count)
        return unless authorization
        data = exact_data!(required: %w[actual_amount], optional: %w[reason])
        snapshot = service.count(
          authorization: authorization,
          actual_amount: data.fetch("actual_amount"),
          reason: data["reason"],
          idempotency_key: idempotency_key
        )
        render_api_success(data: CashSessionPresenter.render(snapshot), status: :created)
      end

      def close
        authorization = cash_authorization(:close)
        return unless authorization
        ensure_empty_data!
        snapshot = service.close(authorization: authorization, idempotency_key: idempotency_key)
        render_api_success(data: CashSessionPresenter.render(snapshot), status: :created)
      end

      def force_close
        data = exact_data!(required: %w[actual_amount reason])
        authorization = cash_authorization(
          :force_close,
          action_intent: cash_intent(
            decision: "force_close",
            attributes: data
          )
        )
        return unless authorization
        snapshot = service.force_close(
          authorization: authorization,
          actual_amount: data.fetch("actual_amount"),
          reason: data.fetch("reason"),
          idempotency_key: idempotency_key
        )
        render_api_success(data: CashSessionPresenter.render(snapshot), status: :created)
      end

      def dispose
        data = exact_data!(required: %w[classification reason])
        authorization = cash_authorization(
          :dispose,
          action_intent: cash_intent(
            decision: data.fetch("classification"),
            attributes: { "reason" => data.fetch("reason") }
          )
        )
        return unless authorization
        snapshot = service.dispose(
          authorization: authorization,
          classification: data.fetch("classification"),
          reason: data.fetch("reason"),
          idempotency_key: idempotency_key
        )
        render_api_success(data: CashSessionPresenter.render(snapshot), status: :created)
      end

      def request_handover
        authorization = cash_authorization(:handover_request)
        return unless authorization
        data = exact_data!(required: %w[incoming_actor_id actual_amount], optional: %w[reason])
        snapshot = service.request_handover(
          authorization: authorization,
          incoming_actor_id: data.fetch("incoming_actor_id"),
          actual_amount: data.fetch("actual_amount"),
          reason: data["reason"],
          idempotency_key: idempotency_key
        )
        render_api_success(data: CashSessionPresenter.render(snapshot), status: :created)
      end

      def accept_handover
        authorization = cash_authorization(:handover_accept)
        return unless authorization
        ensure_empty_data!
        snapshot = service.accept_handover(
          authorization: authorization,
          handover_id: params[:handover_id],
          idempotency_key: idempotency_key
        )
        render_api_success(data: CashSessionPresenter.render(snapshot), status: :created)
      end

      def authorize_movement
        data = exact_data!(
          required: %w[movement_type direction amount source_classification reason evidence_digest],
          optional: %w[discrepancy_id]
        )
        authorization = cash_authorization(
          :authorize_movement,
          action_intent: cash_intent(decision: "authorize", attributes: data)
        )
        return unless authorization
        snapshot = service.authorize_movement(
          authorization: authorization,
          movement_type: data.fetch("movement_type"),
          direction: data.fetch("direction"),
          amount: data.fetch("amount"),
          source_classification: data.fetch("source_classification"),
          reason: data.fetch("reason"),
          evidence_digest: data.fetch("evidence_digest"),
          discrepancy_id: data["discrepancy_id"],
          idempotency_key: idempotency_key
        )
        render_api_success(
          data: CashSessionPresenter.render_movement_authorization(snapshot), status: :created
        )
      end

      def execute_movement
        authorization = cash_authorization(:execute_movement)
        return unless authorization
        data = exact_data!(required: %w[evidence_digest])
        snapshot = service.execute_movement(
          authorization: authorization,
          authorization_id: params[:authorization_id],
          evidence_digest: data.fetch("evidence_digest"),
          idempotency_key: idempotency_key
        )
        render_api_success(
          data: CashSessionPresenter.render_movement_authorization(snapshot), status: :created
        )
      end

      private

      def service
        CashManagementComposition.service
      end

      def cash_authorization(operation, action_intent: nil)
        branch_reference = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        capability = CashOperationAuthorizationAdapter::CAPABILITIES.fetch(operation)
        return unless authorize_pos_business!(
          capability: capability,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference,
          action_intent:
        )

        CashOperationAuthorizationAdapter.new.call(
          identity_authorization: current_business_authorization,
          operation: operation
        )
      rescue ArgumentError, KeyError
        render_resource_not_found
        nil
      end

      def cash_intent(decision:, attributes:)
        Identity::Application::Contracts::BusinessActionIntent.new(
          resource_type: "cash_drawer",
          resource_reference: params[:branch_id],
          approval_decision: decision,
          attributes:
        )
      end

      def exact_data!(required:, optional: [])
        data = request.request_parameters.fetch("data")
        allowed = required + optional
        unless data.is_a?(Hash) && (data.keys - allowed).empty? && required.all? { |key| data.key?(key) }
          raise invalid_request
        end

        data
      rescue KeyError
        raise invalid_request
      end

      def ensure_empty_data!
        data = request.request_parameters["data"]
        return if data.nil? || (data.respond_to?(:empty?) && data.empty?)

        raise invalid_request
      end

      def idempotency_key
        request.headers["Idempotency-Key"]
      end

      def invalid_request
        CashManagement::Domain::Errors::RuleViolation.new("invalid_request", "Cash request is invalid")
      end

      def render_rule_violation(error)
        status = case error.code
        when "resource_not_found" then :not_found
        when "forbidden" then :forbidden
        when "service_unavailable" then :service_unavailable
        when "invalid_request", "cash_amount_invalid" then :unprocessable_content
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
    end
  end
end
