module Api
  module V1
    module Auth
      class SessionsController < BaseController
        include IdentitySessionAuthentication
        include IdentityPasswordRateLimiting
        include Pundit::Authorization

        before_action :prevent_session_response_caching
        before_action :require_same_origin!, only: %i[create destroy]
        before_action :enforce_password_failure_limit!, only: :create
        before_action :authenticate_identity_session!, only: %i[show destroy]
        before_action :verify_identity_csrf!, only: :destroy
        after_action :verify_authorized, only: :show, if: :current_authorization_context

        def create
          result = IdentityComposition.sign_in_use_case.call(
            brand_id: params[:brand_id],
            username: params[:username],
            password: params[:password]
          )
          unless result.issued_session
            return render_password_rate_limit_failure if record_password_failure!

            return render_sign_in_failure(result.failure_code)
          end

          issued = result.issued_session
          revoke_existing_brand_operational_session
          cookies[identity_session_cookie_name] = cookie_options.merge(value: issued.cookie_value)
          cookies[csrf_cookie_name] = csrf_cookie_options.merge(value: issued.csrf_token)
          render json: session_payload(
            issued.actor,
            issued.csrf_token,
            context: trusted_context_for(issued.actor)
          ), status: :created
        end

        def show
          request_record = Identity::Application::Contracts::AuthorizationRequest.new(
            capability: Identity::Application::Contracts::CapabilityIdentifier::SESSION_READ_SELF,
            brand_id: current_authorization_context.brand_id,
            branch_id: nil,
            resource_owner_user_id: current_authorization_context.user_id,
            resource_session_id: current_authorization_context.session_id
          )
          authorize request_record, :show?, policy_class: Identity::SessionPolicy
          details = IdentityComposition.read_own_session_use_case.call(
            context: current_authorization_context,
            request: request_record
          )
          return head :forbidden unless details

          render json: session_payload(details, nil, context: current_authorization_context)
        rescue Pundit::NotAuthorizedError
          head :forbidden
        end

        # This is a discovery hint only. Protected session reads and operations
        # still authenticate and authorize independently on every request.
        def availability
          response.headers["Vary"] = "Cookie"
          workforce_cookie = cookies[identity_session_cookie_name].presence ||
            cookies[Rails.configuration.x.identity.legacy_workforce_session_cookie_name].presence
          owner_cookie = cookies[identity_session_cookie_name].presence ||
            cookies[Rails.configuration.x.platform_auth.legacy_owner_session_cookie_name].presence

          if workforce_cookie && IdentityComposition.validate_session_use_case.call(cookie_value: workforce_cookie)
            return render json: { kind: "workforce" }
          end
          if owner_cookie && OwnerIdentityComposition.authentication_use_case.call(
            operation: :authenticate_session, cookie_value: owner_cookie
          ).success?
            return render json: { kind: "owner" }
          end

          head :no_content
        end

        def destroy
          IdentityComposition.sign_out_use_case.call(
            cookie_value: identity_session_value
          )
          if current_identity_session_transport == :cookie
            cookies.delete(identity_session_cookie_name, cookie_options.except(:value, :expires))
            cookies.delete(
              Rails.configuration.x.identity.legacy_workforce_session_cookie_name,
              cookie_options.except(:value, :expires)
            )
            cookies.delete(
              Rails.configuration.x.platform_auth.legacy_owner_session_cookie_name,
              cookie_options.except(:value, :expires)
            )
            cookies.delete(csrf_cookie_name, csrf_cookie_options.except(:value, :expires))
          end
          head :no_content
        end

        private

        def render_sign_in_failure(code)
          allowed_codes = %w[
            brand_not_found brand_inactive account_not_found account_inactive
            invalid_password membership_not_found
          ]
          render_api_error(
            code: allowed_codes.include?(code.to_s) ? code : "authentication_failed",
            message: nil,
            status: :unauthorized
          )
        end

        def pundit_user
          current_authorization_context
        end

        def prevent_session_response_caching
          response.headers["Cache-Control"] = "no-store"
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

        # This is a non-secret verifier token.  Keeping it in a SameSite cookie
        # lets a newly opened tab recover the session without copying a token
        # through localStorage.  The server still verifies it against the
        # session digest on every state-changing request.
        def csrf_cookie_name
          "after_four_csrf"
        end

        def csrf_cookie_options
          {
            secure: Rails.env.production?,
            httponly: false,
            same_site: :lax,
            path: "/",
            expires: 12.hours.from_now
          }
        end

        def session_payload(actor, csrf_token, context:)
          access = AccessControlComposition.effective_branch_access.call(context:)
          payload = {
            session: {
              user_id: actor.user_id,
              brand_id: actor.brand_id,
              branch_id: actor.branch_id,
              workforce_branch_membership_id: actor.workforce_branch_membership_id,
              role_key: access&.fetch(:role_key, nil),
              effective_capabilities: access&.fetch(:capabilities, []) || []
            }
          }
          payload[:session][:csrf_token] = csrf_token if csrf_token
          payload
        end

        def trusted_context_for(actor)
          Identity::Application::Contracts::TrustedAuthorizationContext.__send__(
            :issue_from_verified_actor,
            actor
          )
        end

        def revoke_existing_brand_operational_session
          existing_brand_operational_cookie_values.each do |existing|
            IdentityComposition.sign_out_use_case.call(cookie_value: existing)
            OwnerIdentityComposition.authentication_use_case.call(
              operation: :sign_out,
              cookie_value: existing
            )
          end
        end

        def existing_brand_operational_cookie_values
          [
            cookies[identity_session_cookie_name],
            cookies[Rails.configuration.x.identity.legacy_workforce_session_cookie_name],
            cookies[Rails.configuration.x.platform_auth.legacy_owner_session_cookie_name]
          ].filter_map(&:presence).uniq
        end
      end
    end
  end
end
