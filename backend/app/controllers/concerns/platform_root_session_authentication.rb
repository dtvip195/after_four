module PlatformRootSessionAuthentication
  extend ActiveSupport::Concern

  included do
    attr_reader :current_platform_context
  end

  private

  def authenticate_platform_root!
    result = platform_root_authentication.call(
      operation: :authenticate_session,
      cookie_value: cookies[platform_root_cookie_name]
    )
    @current_platform_context = result.payload[:context] if result.success?
    return if current_platform_context

    render_platform_authentication_failure
  end

  def verify_platform_root_csrf!
    result = platform_root_authentication.call(
      operation: :verify_csrf,
      context: current_platform_context,
      cookie_value: cookies[platform_root_cookie_name],
      token: request.headers["X-Platform-CSRF-Token"]
    )
    return if result.success?

    render_api_error(
      code: "invalid_request",
      message: "The privileged request could not be verified.",
      status: :unprocessable_content
    )
  end

  def require_platform_same_origin!
    return if request.origin == Rails.configuration.x.identity.browser_origin

    render_api_error(
      code: "invalid_request",
      message: "The privileged request could not be verified.",
      status: :unprocessable_content
    )
  end

  def render_platform_authentication_failure
    render_api_error(
      code: "authentication_required",
      message: "Platform Root authentication is required.",
      status: :unauthorized
    )
  end

  def platform_root_authentication
    PlatformRootIdentityComposition.authentication_use_case
  end

  def platform_root_cookie_name
    Rails.configuration.x.platform_auth.root_session_cookie_name
  end

  def platform_root_cookie_options
    {
      secure: Rails.env.production?,
      httponly: true,
      same_site: :strict,
      path: "/",
      expires: Rails.configuration.x.platform_auth.session_absolute_seconds.seconds.from_now
    }
  end
end
