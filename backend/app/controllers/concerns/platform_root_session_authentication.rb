module PlatformRootSessionAuthentication
  extend ActiveSupport::Concern

  included do
    attr_reader :current_platform_context
    before_action :require_private_platform_ingress!
  end

  private

  attr_reader :current_platform_managed_device

  def authenticate_platform_root!
    result = platform_root_authentication.call(
      operation: :authenticate_session,
      cookie_value: cookies[platform_root_cookie_name],
      managed_device_id: current_platform_managed_device&.id
    )
    @current_platform_context = result.payload[:context] if result.success?
    if current_platform_context
      authorize_authenticated_api_context!
      return
    end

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
      message: "Không thể xác minh yêu cầu đặc quyền. Vui lòng đăng nhập lại.",
      status: :unprocessable_content
    )
  end

  def require_platform_same_origin!
    return if request.origin == Rails.configuration.x.platform_auth.browser_origin

    render_api_error(
      code: "invalid_request",
      message: "Không thể xác minh yêu cầu đặc quyền. Vui lòng đăng nhập lại.",
      status: :unprocessable_content
    )
  end

  def require_private_platform_ingress!
    verifier = PlatformRootIdentityComposition.managed_device_ingress
    return unless verifier.enforced?
    @current_platform_managed_device = verifier.verify(request)
    return if current_platform_managed_device

    head :not_found
  end

  def render_platform_authentication_failure
    render_api_error(
      code: "authentication_required",
      message: "Bạn cần đăng nhập Gốc Nền tảng để tiếp tục.",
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
