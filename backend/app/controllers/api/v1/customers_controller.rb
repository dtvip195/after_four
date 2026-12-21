module Api
  module V1
    class CustomersController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, except: %i[index show purchase_history]
      before_action :verify_identity_csrf!, except: %i[index show purchase_history]

      rescue_from Customers::Domain::Errors::RuleViolation, with: :render_rule_violation
      rescue_from Loyalty::Domain::Errors::RuleViolation, with: :render_loyalty_violation

      def index
        authorization = customer_authorization(:read)
        return unless authorization
        render_api_success(data: service.search(authorization: authorization, query: params[:q]).data)
      end

      def show
        authorization = customer_authorization(:read)
        return unless authorization
        render_api_success(data: service.profile(authorization: authorization, customer_id: params[:id]).data)
      end

      def purchase_history
        authorization = customer_authorization(:read, require_order_read_scope: true)
        return unless authorization
        history = service.purchase_history(
          authorization: authorization, customer_id: params[:id],
          read_scope: current_order_read_scope
        ).data
        render_api_success(
          data: history,
          meta: { total_revenue_amount: history.sum { |purchase| purchase.fetch(:revenue_amount).to_i } }
        )
      end

      def create
        authorization = customer_authorization(:register)
        return unless authorization
        result = service.register(
          authorization: authorization,
          attributes: symbolize(exact_data!(%w[display_name phone], optional: %w[email preferred_language])),
          idempotency_key: idempotency_key
        )
        render_result(result, "customer", created: true)
      end

      def update
        data = exact_data!([], optional: %w[display_name phone email preferred_language])
        intent = action_intent("customer_profile", params[:id], "correct", data)
        authorization = customer_authorization(:manage, action_intent: intent)
        return unless authorization
        result = service.correct(
          authorization: authorization,
          customer_id: params[:id],
          attributes: symbolize(data),
          expected_version: expected_version
        )
        render_result(result, "customer")
      end

      def record_consent
        authorization = customer_authorization(:service)
        return unless authorization
        result = service.record_consent(
          authorization: authorization,
          customer_id: params[:id],
          attributes: symbolize(exact_data!(
            %w[purpose_code decision notice_version collection_context]
          )),
          idempotency_key: idempotency_key
        )
        render_result(result, "customer_consent_event", created: true)
      end

      def add_note
        authorization = customer_authorization(:service)
        return unless authorization
        result = service.add_note(
          authorization: authorization,
          customer_id: params[:id],
          note: exact_data!(%w[note]).fetch("note"),
          idempotency_key: idempotency_key
        )
        render_result(result, "customer_service_note", created: true)
      end

      def open_privacy_case
        data = exact_data!(%w[request_type])
        authorization = customer_authorization(:service)
        return unless authorization
        result = service.open_privacy_case(
          authorization: authorization,
          customer_id: params[:id],
          request_type: data.fetch("request_type"),
          idempotency_key: idempotency_key
        )
        render_result(result, "customer_privacy_case", created: true)
      end

      def decide_privacy_case
        data = exact_data!(%w[decision verification_state reason])
        intent = action_intent("customer_privacy_case", params[:case_id], data.fetch("decision"), data)
        authorization = customer_authorization(:manage, action_intent: intent)
        return unless authorization
        result = service.decide_privacy_case(
          authorization: authorization,
          customer_id: params[:id],
          case_id: params[:case_id],
          decision: data.fetch("decision"),
          verification_state: data.fetch("verification_state"),
          reason: data.fetch("reason"),
          expected_version: expected_version
        )
        render_result(result, "customer_privacy_case")
      end

      def anonymize
        data = exact_data!(%w[privacy_case_id reason])
        intent = action_intent("customer_profile", params[:id], "anonymize", data)
        authorization = customer_authorization(:manage, action_intent: intent)
        return unless authorization
        result = service.anonymize(
          authorization: authorization,
          customer_id: params[:id],
          privacy_case_id: data.fetch("privacy_case_id"),
          expected_version: expected_version
        )
        render_result(result, "customer")
      end

      def associate_order
        data = exact_data!(%w[customer_id])
        authorization = customer_authorization(:associate)
        return unless authorization
        result = service.associate_order(
          authorization: authorization,
          customer_id: data.fetch("customer_id"),
          order_id: params[:order_id],
          expected_version: expected_version
        )
        response.set_header("ETag", %Q("v#{result.data.fetch(:order).lock_version}"))
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(data: {
          customer_id: result.data.fetch(:customer_id),
          order: OrderOperationPresenter.render(result.data.fetch(:order))
        })
      end

      private

      def service = CustomerLoyaltyComposition.operations

      def customer_authorization(operation, action_intent: nil, require_order_read_scope: false)
        branch = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        capability = CustomerAuthorizationAdapter::CAPABILITIES.fetch(operation)
        return unless authorize_pos_business!(
          capability: capability,
          branch_reference: branch,
          resource_branch_reference: branch,
          action_intent: action_intent,
          require_order_read_scope: require_order_read_scope
        )
        CustomerAuthorizationAdapter.new.call(
          identity_authorization: current_business_authorization, operation: operation
        )
      rescue ArgumentError, KeyError
        render_resource_not_found
        nil
      end

      def exact_data!(required, optional: [])
        data = request.request_parameters.fetch("data")
        value = data.respond_to?(:to_unsafe_h) ? data.to_unsafe_h : data
        unless value.is_a?(Hash) && (required - value.keys).empty? &&
            (value.keys - required - optional).empty?
          raise invalid_request
        end
        value
      rescue KeyError
        raise invalid_request
      end

      def action_intent(type, reference, decision, attributes)
        Identity::Application::Contracts::BusinessActionIntent.new(
          resource_type: type,
          resource_reference: reference,
          approval_decision: decision,
          attributes: attributes
        )
      end

      def symbolize(hash) = hash.to_h.transform_keys(&:to_sym)
      def idempotency_key = request.headers["Idempotency-Key"]

      def expected_version
        match = request.headers["If-Match"]&.match(/\A"v(0|[1-9]\d*)"\z/)
        raise invalid_request unless match
        match[1].to_i
      end

      def render_result(result, type, created: false)
        data = result.data
        response.set_header("ETag", %Q("v#{data[:version]}")) if data.is_a?(Hash) && data.key?(:version)
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(
          data: { type: type, id: data.fetch(:id), attributes: data.except(:id) },
          status: created && !result.replayed ? :created : :ok
        )
      end

      def invalid_request
        Customers::Domain::Errors::RuleViolation.new("invalid_request", "Yêu cầu Customer không hợp lệ.")
      end

      def render_rule_violation(error)
        status = case error.code
        when "resource_not_found" then :not_found
        when "forbidden" then :forbidden
        when "invalid_request", "invalid_mobile_number" then :unprocessable_content
        when "concurrent_modification" then :conflict
        else :conflict
        end
        render_api_error(
          code: error.code, message: error.message, status: status,
          details: error.details, retryable: error.code == "concurrent_modification"
        )
      end

      def render_loyalty_violation(error) = render_rule_violation(error)
    end
  end
end
