module Api
  module V1
    class PlatformRootAuthenticationController < BaseController
      include PlatformRootSessionAuthentication

      SECURITY_RATE_LIMIT_STORE = ::Platform::SecurityRateLimitStore.build

      before_action :prevent_privileged_response_caching
      before_action :require_platform_same_origin!, except: :show
      before_action :authenticate_platform_root!,
        only: %i[
          show destroy step_up_options step_up_verify factor_options factor_verify factor_revoke
          rotate_recovery_materials
        ]
      before_action :verify_platform_root_csrf!,
        only: %i[
          destroy step_up_options step_up_verify factor_options factor_verify factor_revoke
          rotate_recovery_materials
        ]

      rate_limit to: 10, within: 1.minute,
        only: %i[
          bootstrap_status bootstrap_options bootstrap_existing_credential_options
          authentication_options recovery_options
        ],
        by: -> { "#{request.remote_ip}:platform-root-#{action_name}" }, store: SECURITY_RATE_LIMIT_STORE,
        with: -> { render_rate_limit_failure }
      rate_limit to: 5, within: 5.minutes,
        only: %i[
          bootstrap_verify bootstrap_existing_credential_verify
          authentication_verify factor_verify recovery_verify
        ],
        by: -> { "#{request.remote_ip}:platform-root-#{action_name}" }, store: SECURITY_RATE_LIMIT_STORE,
        with: -> { render_rate_limit_failure }
      rate_limit to: 10, within: 1.minute,
        only: :step_up_options,
        by: -> { root_step_up_rate_limit_key("options") },
        store: SECURITY_RATE_LIMIT_STORE, with: -> { render_rate_limit_failure }
      rate_limit to: 10, within: 5.minutes,
        only: :step_up_verify,
        by: -> { root_step_up_rate_limit_key("verification") },
        store: SECURITY_RATE_LIMIT_STORE, with: -> { render_rate_limit_failure }
      rate_limit to: 30, within: 5.minutes,
        only: %i[step_up_options step_up_verify],
        by: -> { "#{request.remote_ip}:platform-root-step-up-ip" },
        store: SECURITY_RATE_LIMIT_STORE, with: -> { render_rate_limit_failure }

      def bootstrap_options
        render_authentication_result(
          platform_root_authentication.call(operation: :bootstrap_options, token: params[:token])
        )
      end

      def bootstrap_status
        render_authentication_result(
          platform_root_authentication.call(operation: :bootstrap_status, token: params[:token])
        )
      end

      def bootstrap_verify
        result = platform_root_authentication.call(
          operation: :bootstrap_verify,
          token: params[:token],
          ceremony_id: params[:ceremony_id],
          credential: credential_parameter,
          nickname: params[:nickname],
          transports: params[:transports],
          authenticator_attachment: params[:authenticator_attachment]
        )
        render_authentication_result(result, success_status: :created)
      end

      def bootstrap_existing_credential_options
        render_authentication_result(
          platform_root_authentication.call(
            operation: :bootstrap_existing_credential_options,
            token: params[:token]
          )
        )
      end

      def bootstrap_existing_credential_verify
        result = platform_root_authentication.call(
          operation: :bootstrap_existing_credential_verify,
          token: params[:token],
          ceremony_id: params[:ceremony_id],
          credential: credential_parameter
        )
        render_authentication_result(result, success_status: :created)
      end

      def authentication_options
        render_authentication_result(
          platform_root_authentication.call(operation: :authentication_options)
        )
      end

      def authentication_verify
        result = platform_root_authentication.call(
          operation: :authentication_verify,
          ceremony_id: params[:ceremony_id],
          credential: credential_parameter,
          client_label: request.user_agent
        )
        return render_authentication_result(result) unless result.success?

        cookies[platform_root_cookie_name] = platform_root_cookie_options.merge(
          value: result.payload.fetch(:cookie_value)
        )
        render json: {
          session: {
            root_identity_id: result.payload.fetch(:root_identity_id),
            csrf_token: result.payload.fetch(:csrf_token)
          }
        }, status: :created
      end

      def show
        render json: {
          session: {
            root_identity_id: current_platform_context.root_identity_id,
            session_id: current_platform_context.session_id
          }
        }
      end

      def destroy
        platform_root_authentication.call(
          operation: :sign_out,
          cookie_value: cookies[platform_root_cookie_name]
        )
        cookies.delete(platform_root_cookie_name, platform_root_cookie_options.except(:value, :expires))
        head :no_content
      end

      def step_up_options
        render_authentication_result(
          platform_root_authentication.call(
            operation: :step_up_options,
            context: current_platform_context,
            action_code: params[:action_code],
            target_id: params[:target_id]
          )
        )
      end

      def step_up_verify
        render_authentication_result(
          platform_root_authentication.call(
            operation: :step_up_verify,
            context: current_platform_context,
            ceremony_id: params[:ceremony_id],
            credential: credential_parameter,
            target_id: params[:target_id]
          )
        )
      end

      def factor_options
        render_authentication_result(
          platform_root_authentication.call(
            operation: :factor_options,
            context: current_platform_context
          )
        )
      end

      def factor_verify
        render_authentication_result(
          platform_root_authentication.call(
            operation: :factor_verify,
            context: current_platform_context,
            ceremony_id: params[:ceremony_id],
            credential: credential_parameter,
            nickname: params[:nickname],
            transports: params[:transports],
            authenticator_attachment: params[:authenticator_attachment]
          ),
          success_status: :created
        )
      end

      def factor_revoke
        render_authentication_result(
          platform_root_authentication.call(
            operation: :factor_revoke,
            context: current_platform_context,
            credential_id: params[:id],
            reason: params[:reason]
          )
        )
      end

      def rotate_recovery_materials
        render_authentication_result(
          platform_root_authentication.call(
            operation: :rotate_recovery_materials,
            context: current_platform_context,
            reason: params[:reason]
          )
        )
      end

      def recovery_options
        render_authentication_result(
          platform_root_authentication.call(operation: :recovery_options, token: params[:token])
        )
      end

      def recovery_verify
        render_authentication_result(
          platform_root_authentication.call(
            operation: :recovery_verify,
            token: params[:token],
            ceremony_id: params[:ceremony_id],
            credential: credential_parameter,
            nickname: params[:nickname],
            transports: params[:transports],
            authenticator_attachment: params[:authenticator_attachment]
          ),
          success_status: :created
        )
      end

      private

      def credential_parameter
        value = params.require(:credential)
        value.respond_to?(:to_unsafe_h) ? value.to_unsafe_h : value
      end

      def render_authentication_result(result, success_status: :ok)
        if result.success?
          render json: result.payload, status: success_status
        else
          render_platform_authentication_failure
        end
      end

      def prevent_privileged_response_caching
        response.headers["Cache-Control"] = "no-store"
      end

      def root_step_up_rate_limit_key(bucket)
        root_id = current_platform_context&.root_identity_id || "missing-root"
        session_id = current_platform_context&.session_id || "missing-session"
        "#{root_id}:#{session_id}:platform-root-step-up-#{bucket}"
      end

      def render_rate_limit_failure
        render_api_error(
          code: "rate_limited",
          message: "Too many privileged authentication attempts.",
          status: :too_many_requests,
          retryable: true
        )
      end
    end
  end
end
