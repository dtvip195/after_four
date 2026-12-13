module Api
  module V1
    class DailyClosingsController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, except: :show
      before_action :verify_identity_csrf!, except: :show

      rescue_from Reporting::Domain::Errors::RuleViolation, with: :render_rule_violation

      def show
        authorization = reporting_authorization(:read)
        return unless authorization

        render_api_success(
          data: DailyClosingPresenter.render_result(
            service.read(operating_day: params[:operating_day], authorization: authorization)
          )
        )
      end

      def prepare
        authorization = reporting_authorization(:prepare)
        return unless authorization
        ensure_empty_data!
        result = service.prepare(
          operating_day: params[:operating_day],
          idempotency_key: idempotency_key,
          authorization: authorization,
          session_secret: identity_session_database_secret
        )
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(
          data: DailyClosingPresenter.render_result(result),
          status: result.replayed ? :ok : :created
        )
      end

      def finalize
        ensure_empty_data!
        authorization = reporting_authorization(
          :finalize,
          action_intent: Identity::Application::Contracts::BusinessActionIntent.new(
            resource_type: "daily_closing",
            resource_reference: params[:operating_day],
            approval_decision: "finalize",
            attributes: {}
          )
        )
        return unless authorization
        result = service.finalize(
          operating_day: params[:operating_day],
          idempotency_key: idempotency_key,
          authorization: authorization,
          session_secret: identity_session_database_secret
        )
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(
          data: DailyClosingPresenter.render_result(result),
          status: result.replayed ? :ok : :created
        )
      end

      private

      def service = ReportingComposition.service

      def reporting_authorization(operation, action_intent: nil)
        branch_reference = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        capability = DailyClosingAuthorizationAdapter::CAPABILITIES.fetch(operation)
        return unless authorize_pos_business!(
          capability: capability,
          branch_reference: branch_reference,
          resource_branch_reference: branch_reference,
          action_intent:
        )

        DailyClosingAuthorizationAdapter.new.call(
          identity_authorization: current_business_authorization,
          operation: operation
        )
      rescue ArgumentError, KeyError
        render_resource_not_found
        nil
      end

      def ensure_empty_data!
        data = request.request_parameters["data"]
        return if data.nil? || (data.respond_to?(:empty?) && data.empty?)

        raise Reporting::Domain::Errors::RuleViolation.new(
          "invalid_request", "Daily Closing request is invalid"
        )
      end

      def idempotency_key = request.headers["Idempotency-Key"]

      def render_rule_violation(error)
        status = case error.code
        when "resource_not_found" then :not_found
        when "forbidden" then :forbidden
        when "daily_closing_configuration_invalid" then :service_unavailable
        when "invalid_request", "daily_closing_day_invalid" then :unprocessable_content
        else :conflict
        end
        render_api_error(
          code: error.code,
          message: error.message,
          status: status,
          details: error.details,
          retryable: error.code == "concurrent_modification"
        )
      end
    end
  end
end
