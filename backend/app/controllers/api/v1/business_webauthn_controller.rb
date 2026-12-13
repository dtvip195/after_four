module Api
  module V1
    class BusinessWebauthnController < BaseController
      include IdentitySessionAuthentication

      SECURITY_RATE_LIMIT_STORE = ::Platform::SecurityRateLimitStore.build
      AUTHENTICATED_ACTIONS = %i[
        registration_options registration_verify session_options session_verify
        action_options action_verify
      ].freeze

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :require_same_origin!
      before_action :authenticate_identity_session!, only: AUTHENTICATED_ACTIONS
      before_action :verify_identity_csrf!, only: AUTHENTICATED_ACTIONS

      rate_limit to: 10, within: 1.minute,
        only: :authentication_options,
        by: -> { "#{request.remote_ip}:business-webauthn-authentication-options" },
        store: SECURITY_RATE_LIMIT_STORE, with: -> { render_rate_limit_failure }
      rate_limit to: 10, within: 5.minutes,
        only: :authentication_verify,
        by: -> { "#{request.remote_ip}:business-webauthn-authentication-verification" },
        store: SECURITY_RATE_LIMIT_STORE, with: -> { render_rate_limit_failure }
      rate_limit to: 10, within: 1.minute,
        only: %i[session_options action_options registration_options],
        by: -> { authenticated_rate_limit_key("options") },
        store: SECURITY_RATE_LIMIT_STORE, with: -> { render_rate_limit_failure }
      rate_limit to: 10, within: 5.minutes,
        only: %i[session_verify action_verify registration_verify],
        by: -> { authenticated_rate_limit_key("verification") },
        store: SECURITY_RATE_LIMIT_STORE, with: -> { render_rate_limit_failure }

      def authentication_options
        render_result(service.call(operation: :authentication_options, input: {
          organization_id: params[:organization_id],
          username: params[:username],
          branch_id: params[:branch_id]
        }))
      end

      def authentication_verify
        result = service.call(operation: :authentication_verify, input: {
          ceremony_id: params[:ceremony_id],
          credential: credential_parameter
        })
        return render_result(result) unless result.success?

        cookies[identity_session_cookie_name] = cookie_options.merge(
          value: result.payload.fetch(:cookie_value)
        )
        render json: {
          session: {
            user_id: result.payload.fetch(:user_id),
            organization_id: result.payload.fetch(:organization_id),
            csrf_token: result.payload.fetch(:csrf_token)
          }
        }, status: :created
      end

      def registration_options
        render_authenticated(:registration_options, branch_id: params[:branch_id])
      end

      def registration_verify
        render_authenticated(
          :registration_verify,
          branch_id: params[:branch_id],
          ceremony_id: params[:ceremony_id],
          credential: credential_parameter,
          nickname: params[:nickname],
          transports: params[:transports],
          authenticator_attachment: params[:authenticator_attachment]
        )
      end

      def session_options
        render_authenticated(:session_options, branch_id: params[:branch_id])
      end

      def session_verify
        render_authenticated(
          :session_verify,
          branch_id: params[:branch_id],
          ceremony_id: params[:ceremony_id],
          credential: credential_parameter
        )
      end

      def action_options
        intent = action_intent
        return render_invalid_action_intent unless intent

        render_authenticated(
          :action_options,
          branch_id: params[:branch_id],
          action_code: params[:action_code],
          intent: intent
        )
      end

      def action_verify
        intent = action_intent
        return render_invalid_action_intent unless intent

        render_authenticated(
          :action_verify,
          branch_id: params[:branch_id],
          action_code: params[:action_code],
          ceremony_id: params[:ceremony_id],
          credential: credential_parameter,
          intent: intent
        )
      end

      private

      def service = BusinessAuthenticationComposition.service

      def render_authenticated(operation, **input)
        render_result(service.call(
          operation:,
          input: input.merge(context: current_authorization_context)
        ), success_status: operation.to_s.end_with?("verify") ? :created : :ok)
      end

      def action_intent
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

      def render_invalid_action_intent
        render_api_error(
          code: "invalid_action_intent",
          message: "The action authorization intent is malformed.",
          status: :unprocessable_content
        )
      end

      def credential_parameter
        value = params.require(:credential)
        value.respond_to?(:to_unsafe_h) ? value.to_unsafe_h : value
      end

      def render_result(result, success_status: :ok)
        return render(json: result.payload, status: success_status) if result.success?

        render_api_error(
          code: "webauthn_verification_failed",
          message: "Không thể xác minh WebAuthn cho tài khoản này.",
          status: :unauthorized
        )
      end

      def render_rate_limit_failure
        render_api_error(
          code: "rate_limited",
          message: "Quá nhiều lần xác minh WebAuthn.",
          status: :too_many_requests,
          retryable: true
        )
      end

      def authenticated_rate_limit_key(bucket)
        session_id = current_authorization_context&.session_id || "missing-authenticated-session"
        "#{session_id}:business-webauthn-authenticated-#{bucket}"
      end

      def cookie_options
        {
          secure: Rails.env.production?,
          httponly: true,
          same_site: :lax,
          path: "/",
          expires: 12.hours.from_now
        }
      end
    end
  end
end
