module Api
  module V1
    class OwnerAuthenticationController < BaseController
      include OwnerSessionAuthentication

      SECURITY_RATE_LIMIT_STORE = ::Platform::SecurityRateLimitStore.build

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :require_owner_same_origin!, except: :show
      before_action :authenticate_owner!,
        only: %i[show destroy step_up_options step_up_verify factor_options factor_verify factor_revoke]
      before_action :verify_owner_csrf!,
        only: %i[destroy step_up_options step_up_verify factor_options factor_verify factor_revoke]

      rate_limit to: 10, within: 1.minute,
        only: %i[invitation_options authentication_options recovery_options],
        by: -> { "#{request.remote_ip}:owner-#{action_name}" }, store: SECURITY_RATE_LIMIT_STORE,
        with: -> { render_rate_limit_failure }
      rate_limit to: 5, within: 5.minutes,
        only: %i[invitation_verify authentication_verify legacy_authentication_verify factor_verify recovery_verify],
        by: -> { "#{request.remote_ip}:owner-#{action_name}" }, store: SECURITY_RATE_LIMIT_STORE,
        with: -> { render_rate_limit_failure }
      rate_limit to: 10, within: 1.minute,
        only: :step_up_options,
        by: -> { owner_step_up_rate_limit_key("options") },
        store: SECURITY_RATE_LIMIT_STORE, with: -> { render_rate_limit_failure }
      rate_limit to: 10, within: 5.minutes,
        only: :step_up_verify,
        by: -> { owner_step_up_rate_limit_key("verification") },
        store: SECURITY_RATE_LIMIT_STORE, with: -> { render_rate_limit_failure }
      rate_limit to: 30, within: 5.minutes,
        only: %i[step_up_options step_up_verify],
        by: -> { "#{request.remote_ip}:owner-step-up-ip" },
        store: SECURITY_RATE_LIMIT_STORE, with: -> { render_rate_limit_failure }

      def invitation_options
        render_result(owner_authentication.call(operation: :legacy_invitation_options, token: params[:token]))
      end

      def invitation_verify
        render_result(
          owner_authentication.call(
            operation: :legacy_invitation_verify, token: params[:token],
            ceremony_id: params[:ceremony_id], credential: credential_parameter,
            nickname: params[:nickname], transports: params[:transports],
            authenticator_attachment: params[:authenticator_attachment]
          ),
          success_status: :created
        )
      end

      def authentication_options
        render_result(owner_authentication.call(
          operation: :legacy_authentication_options,
          email: params[:email]
        ))
      end

      def authentication_verify
        result = owner_authentication.call(
          operation: :authentication_verify,
          brand_identifier: params[:brand_id],
          owner_identifier: params[:owner_id],
          password: params[:password]
        )
        return render_result(result) unless result.success?

        cookies[owner_cookie_name] = owner_cookie_options.merge(value: result.payload.fetch(:cookie_value))
        render json: {
          session: { owner_identity_id: result.payload.fetch(:owner_identity_id),
                     brand_id: result.payload.fetch(:brand_id),
                     csrf_token: result.payload.fetch(:csrf_token) }
        }, status: :created
      end

      def legacy_authentication_verify
        result = owner_authentication.call(
          operation: :legacy_authentication_verify,
          ceremony_id: params[:ceremony_id], credential: credential_parameter
        )
        return render_result(result) unless result.success?

        cookies[owner_cookie_name] = owner_cookie_options.merge(value: result.payload.fetch(:cookie_value))
        render json: {
          session: { owner_identity_id: result.payload.fetch(:owner_identity_id),
                     csrf_token: result.payload.fetch(:csrf_token),
                     migration_session: true }
        }, status: :created
      end

      def show
        render json: {
          session: { owner_identity_id: current_owner_context.owner_identity_id,
                     brand_id: current_owner_context.brand_id,
                     session_id: current_owner_context.session_id }
        }
      end

      def destroy
        owner_authentication.call(operation: :sign_out, cookie_value: cookies[owner_cookie_name])
        cookies.delete(owner_cookie_name, owner_cookie_options.except(:value, :expires))
        head :no_content
      end

      def step_up_options
        intent = command_intent_parameter
        return render_invalid_command_intent if params.key?(:intent) && !intent

        render_result(owner_authentication.call(
          operation: :step_up_options,
          context: current_owner_context,
          action_code: params[:action_code],
          target_id: params[:target_id],
          intent: intent
        ))
      end

      def step_up_verify
        intent = command_intent_parameter
        return render_invalid_command_intent if params.key?(:intent) && !intent

        render_result(owner_authentication.call(
          operation: :step_up_verify,
          context: current_owner_context,
          action_code: params[:action_code],
          password: params[:password],
          ceremony_id: params[:ceremony_id],
          credential: params.key?(:credential) ? credential_parameter : nil,
          target_id: params[:target_id],
          intent: intent
        ))
      end

      def factor_options
        render_result(owner_authentication.call(
          operation: :legacy_factor_options,
          context: current_owner_context
        ))
      end

      def factor_verify
        render_result(owner_authentication.call(
          operation: :legacy_factor_verify,
          context: current_owner_context,
          ceremony_id: params[:ceremony_id],
          credential: credential_parameter,
          nickname: params[:nickname],
          transports: params[:transports],
          authenticator_attachment: params[:authenticator_attachment]
        ), success_status: :created)
      end

      def factor_revoke
        render_result(owner_authentication.call(
          operation: :legacy_factor_revoke,
          context: current_owner_context,
          credential_id: params[:id],
          reason: params[:reason]
        ))
      end

      def recovery_options
        render_result(owner_authentication.call(operation: :legacy_recovery_options, token: params[:token]))
      end

      def recovery_verify
        render_result(owner_authentication.call(
          operation: :legacy_recovery_verify,
          token: params[:token],
          ceremony_id: params[:ceremony_id],
          credential: credential_parameter,
          nickname: params[:nickname],
          transports: params[:transports],
          authenticator_attachment: params[:authenticator_attachment]
        ), success_status: :created)
      end

      private

      def credential_parameter
        value = params.require(:credential)
        value.respond_to?(:to_unsafe_h) ? value.to_unsafe_h : value
      end

      def command_intent_parameter
        return nil unless params.key?(:intent)

        value = params.require(:intent)
        value = value.to_unsafe_h if value.respond_to?(:to_unsafe_h)
        Identity::Application::Contracts::BusinessActionIntent.new(
          resource_type: value.fetch("resource_type"),
          resource_reference: value.fetch("resource_reference"),
          approval_decision: value.fetch("approval_decision"),
          attributes: value.fetch("attributes", {})
        )
      rescue ActionController::ParameterMissing, ArgumentError, KeyError, TypeError
        nil
      end

      def render_invalid_command_intent
        render_api_error(
          code: "invalid_action_intent",
          message: "Yêu cầu xác thực lệnh của Owner không hợp lệ.",
          status: :unprocessable_content
        )
      end

      def owner_step_up_rate_limit_key(bucket)
        owner_id = current_owner_context&.owner_identity_id || "missing-owner"
        session_id = current_owner_context&.session_id || "missing-session"
        "#{owner_id}:#{session_id}:owner-step-up-#{bucket}"
      end

      def require_owner_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(code: "invalid_request", message: "Không thể xác minh yêu cầu của Owner.",
          status: :unprocessable_content)
      end

      def render_result(result, success_status: :ok)
        return render(json: result.payload, status: success_status) if result.success?

        render_owner_authentication_failure
      end

      def render_rate_limit_failure
        render_api_error(code: "rate_limited", message: "Quá nhiều lần xác thực Owner. Vui lòng chờ rồi thử lại.",
          status: :too_many_requests, retryable: true)
      end
    end
  end
end
