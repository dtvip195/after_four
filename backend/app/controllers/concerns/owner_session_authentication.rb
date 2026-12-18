module OwnerSessionAuthentication
  extend ActiveSupport::Concern

  included do
    attr_reader :current_owner_context
  end

  private

  def authenticate_owner!
    result = owner_authentication.call(
      operation: :authenticate_session,
      cookie_value: owner_cookie_value
    )
    @current_owner_context = result.payload[:context] if result.success?
    if current_owner_context
      authorize_authenticated_api_context!
      return
    end

    render_owner_authentication_failure
  end

  def verify_owner_csrf!
    result = owner_authentication.call(
      operation: :verify_csrf,
      context: current_owner_context,
      cookie_value: owner_cookie_value,
      token: request.headers["X-Owner-CSRF-Token"]
    )
    return if result.success?

    render_api_error(code: "invalid_request", message: "Không thể xác minh yêu cầu của chủ sở hữu.",
      status: :unprocessable_content)
  end

  def render_owner_authentication_failure
    render_api_error(code: "authentication_required", message: "Bạn cần đăng nhập chủ sở hữu để tiếp tục.",
      status: :unauthorized)
  end

  def owner_authentication
    OwnerIdentityComposition.authentication_use_case
  end

  def owner_cookie_name
    Rails.configuration.x.platform_auth.owner_session_cookie_name
  end

  def owner_cookie_value
    cookies[owner_cookie_name].presence ||
      cookies[Rails.configuration.x.platform_auth.legacy_owner_session_cookie_name].presence
  end

  def owner_cookie_options
    {
      secure: Rails.env.production?, httponly: true, same_site: :strict, path: "/",
      expires: Rails.configuration.x.platform_auth.session_absolute_seconds.seconds.from_now
    }
  end
end
