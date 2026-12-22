module Api
  module V1
    module Mobile
      class SessionsController < BaseController
        include IdentitySessionAuthentication
        include IdentityPasswordRateLimiting

        before_action :prevent_session_response_caching
        before_action :enforce_password_failure_limit!, only: :create
        before_action :validate_identity_session!, only: :show
        before_action :authenticate_identity_session!, only: :destroy
        before_action :require_bearer_identity_session!, only: %i[show destroy]

        def create
          result = IdentityComposition.sign_in_use_case.call(
            brand_id: params[:brand_id],
            username: params[:username],
            password: params[:password]
          )
          unless result.issued_session
            return render_password_rate_limit_failure if record_password_failure!

            return render_api_error(
              # Mobile clients intentionally retain their established generic
              # authentication boundary. The field-specific contract is
              # limited to the web workforce/owner sign-in surfaces and must
              # not turn this endpoint into an account-enumeration oracle.
              code: "authentication_required",
              message: nil,
              status: :unauthorized
            )
          end

          render json: mobile_session_payload(result.issued_session), status: :created
        end

        def show
          render json: {
            session: {
              id: current_authorization_context.session_id,
              user_id: current_authorization_context.user_id,
              brand_id: current_authorization_context.brand_id,
              branch_id: current_authorization_context.branch_id,
              workforce_branch_membership_id: current_authorization_context.workforce_branch_membership_id
            }
          }
        end

        def destroy
          IdentityComposition.sign_out_use_case.call(cookie_value: identity_session_value)
          head :no_content
        end

        private

        def prevent_session_response_caching
          response.headers["Cache-Control"] = "no-store"
          response.headers["Pragma"] = "no-cache"
        end

        def require_bearer_identity_session!
          return if bearer_identity_session?

          render_authentication_failure
        end

        def mobile_session_payload(issued)
          {
            session: {
              id: issued.actor.session_id,
              user_id: issued.actor.user_id,
              brand_id: issued.actor.brand_id,
              branch_id: issued.actor.branch_id,
              workforce_branch_membership_id: issued.actor.workforce_branch_membership_id,
              token: issued.cookie_value,
              idle_expires_at: issued.idle_expires_at.iso8601,
              absolute_expires_at: issued.absolute_expires_at.iso8601
            }
          }
        end
      end
    end
  end
end
