module Api
  module V1
    class PreparationExecutionController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!
      before_action :verify_identity_csrf!

      rescue_from Preparation::Application::Ports::PreparationTicketRepository::NotFound,
        with: :render_resource_not_found
      rescue_from Preparation::Domain::Errors::RuleViolation, with: :render_rule_violation
      rescue_from Platform::AuditEvidence::Application::Errors::EventNotApproved,
        Platform::AuditEvidence::Application::Errors::SecurityControlFailure,
        Platform::AuditEvidence::Application::Errors::StorageUnavailable,
        Platform::AuditEvidence::Application::Errors::ConflictingReplay,
        with: :render_service_unavailable
      def start_item
        execute_item(:item_start, PreparationComposition.start_preparation_item_use_case)
      end

      def complete_item
        execute_item(:item_complete, PreparationComposition.complete_preparation_item_use_case)
      end

      def complete_ticket
        authorization = preparation_authorization(:ticket_complete)
        return unless authorization
        ensure_empty_data!
        ticket_reference = preparation_ticket_reference(params[:id])
        return render_resource_not_found unless ticket_reference
        return unless visible_ticket?(ticket_reference)

        result = PreparationComposition.complete_preparation_ticket_use_case.call(
          authorization: authorization,
          ticket_id: ticket_reference.value,
          idempotency_key: idempotency_key,
          expected_version: expected_version,
          session_secret: identity_session_database_secret
        )
        render_result(result)
      end

      private

      def execute_item(operation, use_case)
        authorization = preparation_authorization(operation)
        return unless authorization
        ensure_empty_data!
        ticket_reference = preparation_ticket_reference(params[:ticket_id])
        item_reference = preparation_item_reference(params[:id])
        return render_resource_not_found unless ticket_reference && item_reference
        return unless visible_ticket?(ticket_reference)

        result = use_case.call(
          authorization: authorization,
          ticket_id: ticket_reference.value,
          item_id: item_reference.value,
          idempotency_key: idempotency_key,
          expected_version: expected_version,
          session_secret: identity_session_database_secret
        )
        render_result(result)
      end

      def preparation_authorization(operation)
        branch_reference = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        capability = PreparationCommandAuthorizationAdapter::CAPABILITIES.fetch(operation)
        return unless authorize_pos_business!(
          capability: capability,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference,
          require_order_read_scope: true
        )

        PreparationCommandAuthorizationAdapter.new.call(
          identity_authorization: current_business_authorization,
          operation: operation,
          visibility_scope: PreparationOrderVisibilityScopeAdapter.new.call(
            read_scope: current_order_read_scope
          )
        )
      rescue ArgumentError, KeyError
        render_resource_not_found
        nil
      end

      def visible_ticket?(ticket_reference)
        result = PreparationComposition.preparation_ticket_query.call(
          branch_reference: Preparation::Application::Contracts::BranchReference.new(
            current_business_authorization.branch_id
          ),
          ticket_reference:,
          visibility_scope: PreparationOrderVisibilityScopeAdapter.new.call(
            read_scope: current_order_read_scope
          )
        )
        return true if result.found?

        render_resource_not_found
        false
      end

      def preparation_ticket_reference(value)
        Preparation::Application::Contracts::PreparationTicketReference.new(value)
      rescue ArgumentError
        nil
      end

      def preparation_item_reference(value)
        Preparation::Application::Contracts::PreparationTicketReference.new(value)
      rescue ArgumentError
        nil
      end

      def render_result(result)
        response.set_header("ETag", PreparationTicketPresenter.etag(result.ticket))
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(data: PreparationTicketPresenter.render(result.ticket))
      end

      def ensure_empty_data!
        value = params[:data]
        return if value.nil? || (value.respond_to?(:empty?) && value.empty?)

        raise invalid_request
      end

      def idempotency_key
        value = request.headers["Idempotency-Key"]
        return value if value.is_a?(String) && value.length.between?(16, 200) &&
          value.match?(/\A[\x21-\x7E]+\z/)

        raise invalid_request
      end

      def expected_version
        raw = request.headers["If-Match"]
        match = raw&.match(/\A"v(0|[1-9]\d*)"\z/)
        return match[1].to_i if match

        raise invalid_request
      end

      def invalid_request
        Preparation::Domain::Errors::RuleViolation.new(
          "invalid_request",
          "Preparation execution request is invalid"
        )
      end

      def render_rule_violation(error)
        status = case error.code
        when "resource_not_found" then :not_found
        when "forbidden" then :forbidden
        when "service_unavailable" then :service_unavailable
        when "invalid_request" then :unprocessable_content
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

      def render_service_unavailable(_error = nil)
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
