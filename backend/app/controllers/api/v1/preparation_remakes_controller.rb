module Api
  module V1
    class PreparationRemakesController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, except: :index
      before_action :verify_identity_csrf!, except: :index

      rescue_from Preparation::Domain::Errors::RuleViolation, with: :render_rule_violation

      def index
        authorization = remake_authorization(:read)
        return unless authorization
        records = service.list(
          authorization: authorization, order_id: params[:order_id], case_id: params[:case_id]
        )
        render_api_success(data: records.map { |record| PreparationRemakePresenter.render(record) })
      end

      def create
        authorization = remake_authorization(:request)
        return unless authorization
        data = exact_data!(%w[original_preparation_item_id reason])
        record = service.request(
          authorization: authorization,
          order_id: params[:order_id],
          case_id: params[:case_id],
          item_id: data.fetch("original_preparation_item_id"),
          reason: data.fetch("reason"),
          idempotency_key: request.headers["Idempotency-Key"]
        )
        render_api_success(data: PreparationRemakePresenter.render(record), status: :created)
      end

      def approve
        transition(:approve)
      end

      def queue
        transition(:queue)
      end

      def complete
        transition(:complete)
      end

      private

      def service = RemakeComposition.service

      def transition(operation)
        ensure_empty_data!
        action_intent = if operation == :approve
          Identity::Application::Contracts::BusinessActionIntent.new(
            resource_type: "preparation_remake",
            resource_reference: params[:remake_id],
            approval_decision: "approve",
            attributes: { "order_id" => params[:order_id], "case_id" => params[:case_id] }
          )
        end
        authorization = remake_authorization(operation, action_intent:)
        return unless authorization
        record = service.public_send(
          operation,
          authorization: authorization,
          order_id: params[:order_id],
          case_id: params[:case_id],
          remake_id: params[:remake_id],
          idempotency_key: request.headers["Idempotency-Key"]
        )
        render_api_success(data: PreparationRemakePresenter.render(record), status: :created)
      end

      def remake_authorization(operation, action_intent: nil)
        branch_reference = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        capability = RemakeAuthorizationAdapter::CAPABILITIES.fetch(operation)
        return unless authorize_pos_business!(
          capability: capability,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference,
          action_intent:
        )
        RemakeAuthorizationAdapter.new.call(
          identity_authorization: current_business_authorization, operation: operation
        )
      rescue ArgumentError, KeyError
        render_resource_not_found
        nil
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

      def invalid_request = Preparation::Domain::Errors::RuleViolation.new("invalid_request", "Remake request is invalid")

      def render_rule_violation(error)
        status = case error.code
        when "resource_not_found" then :not_found
        when "forbidden" then :forbidden
        when "invalid_request", "reason_required" then :unprocessable_content
        else :conflict
        end
        render_api_error(code: error.code, message: error.message, status: status)
      end
    end
  end
end
