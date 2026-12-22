module Api
  module V1
    class OwnerAuthenticationController < BaseController
      include OwnerSessionAuthentication

      SECURITY_RATE_LIMIT_STORE = ::Platform::SecurityRateLimitStore.build

      before_action { response.headers["Cache-Control"] = "no-store" }
      before_action :require_owner_same_origin!, except: :show
      before_action :authenticate_owner!,
        only: %i[show destroy step_up_options step_up_verify]
      before_action :verify_owner_csrf!,
        only: %i[destroy step_up_options step_up_verify]

      rate_limit to: 5, within: 5.minutes,
        only: :authentication_verify,
        by: -> { "#{request.remote_ip}:owner-authentication" },
        store: SECURITY_RATE_LIMIT_STORE,
        with: -> { render_rate_limit_failure }
      rate_limit to: 10, within: 5.minutes,
        only: %i[step_up_options step_up_verify],
        by: -> { owner_step_up_rate_limit_key },
        store: SECURITY_RATE_LIMIT_STORE,
        with: -> { render_rate_limit_failure }

      def authentication_verify
        result = owner_authentication.call(
          operation: :authentication_verify,
          brand_identifier: params[:brand_id],
          owner_identifier: params[:owner_id],
          password: params[:password]
        )
        return render_result(result) unless result.success?

        revoke_existing_brand_operational_session
        cookies[owner_cookie_name] = owner_cookie_options.merge(value: result.payload.fetch(:cookie_value))
        cookies[csrf_cookie_name] = csrf_cookie_options.merge(value: result.payload.fetch(:csrf_token))
        render json: {
          session: {
            owner_identity_id: result.payload.fetch(:owner_identity_id),
            owner_name: result.payload.fetch(:owner_name),
            brand_id: result.payload.fetch(:brand_id),
            selected_branch_id: nil,
            csrf_token: result.payload.fetch(:csrf_token)
          }
        }, status: :created
      end

      def show
        profile = owner_authentication.call(
          operation: :owner_profile,
          owner_identity_id: current_owner_context.owner_identity_id
        )
        render json: {
          session: {
            owner_identity_id: current_owner_context.owner_identity_id,
            owner_name: profile.payload[:owner_name],
            brand_id: current_owner_context.brand_id,
            selected_branch_id: current_owner_context.selected_branch_id,
            session_id: current_owner_context.session_id
          }
        }
      end

      def destroy
        owner_authentication.call(operation: :sign_out, cookie_value: owner_cookie_value)
        cookies.delete(owner_cookie_name, owner_cookie_options.except(:value, :expires))
        cookies.delete(
          Rails.configuration.x.platform_auth.legacy_owner_session_cookie_name,
          owner_cookie_options.except(:value, :expires)
        )
        cookies.delete(
          Rails.configuration.x.identity.legacy_workforce_session_cookie_name,
          owner_cookie_options.except(:value, :expires)
        )
        cookies.delete(csrf_cookie_name, csrf_cookie_options.except(:value, :expires))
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
          intent:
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
          target_id: params[:target_id],
          intent:
        ))
      end

      private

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

      def revoke_existing_brand_operational_session
        existing_brand_operational_cookie_values.each do |existing|
          owner_authentication.call(operation: :sign_out, cookie_value: existing)
          IdentityComposition.sign_out_use_case.call(cookie_value: existing)
        end
      end

      def existing_brand_operational_cookie_values
        [
          cookies[owner_cookie_name],
          cookies[Rails.configuration.x.platform_auth.legacy_owner_session_cookie_name],
          cookies[Rails.configuration.x.identity.legacy_workforce_session_cookie_name]
        ].filter_map(&:presence).uniq
      end

      def render_invalid_command_intent
        render_api_error(
          code: "invalid_action_intent",
          message: "Yêu cầu xác thực lệnh của chủ sở hữu không hợp lệ.",
          status: :unprocessable_content
        )
      end

      def owner_step_up_rate_limit_key
        owner_id = current_owner_context&.owner_identity_id || "missing-owner"
        session_id = current_owner_context&.session_id || "missing-session"
        "#{owner_id}:#{session_id}:owner-step-up"
      end

      def require_owner_same_origin!
        return if request.origin == Rails.configuration.x.identity.browser_origin

        render_api_error(
          code: "invalid_request",
          message: "Không thể xác minh yêu cầu của chủ sở hữu.",
          status: :unprocessable_content
        )
      end

      def csrf_cookie_name
        "after_four_csrf"
      end

      def csrf_cookie_options
        {
          secure: Rails.env.production?,
          httponly: false,
          same_site: :lax,
          path: "/",
          expires: Rails.configuration.x.platform_auth.session_absolute_seconds.seconds.from_now
        }
      end

      def render_result(result, success_status: :ok)
        return render_api_success(data: result.payload, status: success_status) if result.success?

        render_api_error(
          code: result.error_code || "owner_authentication_failed",
          message: "Không thể hoàn tất yêu cầu xác thực chủ sở hữu.",
          status: :unauthorized
        )
      end

      def render_rate_limit_failure
        render_api_error(
          code: "rate_limited",
          message: "Quá nhiều yêu cầu xác thực chủ sở hữu. Vui lòng thử lại sau.",
          status: :too_many_requests,
          retryable: true
        )
      end
    end
  end
end
