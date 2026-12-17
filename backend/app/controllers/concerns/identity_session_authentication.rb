module IdentitySessionAuthentication
  extend ActiveSupport::Concern

  SessionCredential = Data.define(:value, :transport)
  private_constant :SessionCredential

  included do
    attr_reader :current_authorization_context, :current_identity_session_transport
    class_attribute :owner_brand_operational_session_enabled,
      instance_writer: false,
      default: false
  end

  private

  def authenticate_identity_session!
    establish_identity_session!(IdentityComposition.authenticate_session_use_case)
  end

  def validate_identity_session!
    establish_identity_session!(IdentityComposition.validate_session_use_case)
  end

  def establish_identity_session!(use_case)
    credential = identity_session_credential
    @current_authorization_context = use_case.call(
      cookie_value: credential&.value
    )
    if current_authorization_context
      @current_identity_session_transport = credential.transport
      authorize_authenticated_api_context!
      return
    end

    if owner_brand_operational_session_enabled && credential&.transport == :cookie
      owner_result = OwnerIdentityComposition.authentication_use_case.call(
        operation: :authenticate_session,
        cookie_value: credential.value
      )
      if owner_result.success?
        @current_authorization_context = owner_result.payload.fetch(:context)
        @current_identity_session_transport = :owner_cookie
        authorize_authenticated_api_context!
        return
      end
    end

    render_authentication_failure
  end

  def verify_identity_csrf!
    return if current_authorization_context && bearer_identity_session?

    token = request.headers["X-CSRF-Token"]
    valid = if owner_operational_session?
      owner_token = request.headers["X-Owner-CSRF-Token"].presence || token
      OwnerIdentityComposition.authentication_use_case.call(
        operation: :verify_csrf,
        context: current_authorization_context,
        cookie_value: identity_session_value,
        token: owner_token
      ).success?
    else
      current_authorization_context && IdentityComposition.dependencies.session_store.verify_csrf(
        actor: current_authorization_context,
        cookie_value: identity_session_value,
        token: token
      )
    end
    return if valid

    render_api_error(
      code: "invalid_request",
      message: "Không thể xác minh yêu cầu.",
      status: :unprocessable_content
    )
  end

  def require_same_origin!
    return if current_authorization_context && bearer_identity_session?

    allowed_origin = Rails.configuration.x.identity.browser_origin
    return if request.origin == allowed_origin

    render_api_error(
      code: "invalid_request",
      message: "Không thể xác minh yêu cầu.",
      status: :unprocessable_content
    )
  end

  def render_authentication_failure
    render_api_error(
      code: "authentication_required",
      message: "Không thể xác thực tài khoản hoặc phiên làm việc.",
      status: :unauthorized
    )
  end

  def identity_session_cookie_name
    Rails.configuration.x.identity.session_cookie_name
  end

  def identity_session_value
    identity_session_credential&.value
  end

  def bearer_identity_session?
    current_identity_session_transport == :bearer
  end

  def owner_operational_session?
    Identity::Application::Contracts::TrustedOwnerContext.trusted?(
      current_authorization_context
    )
  end

  def identity_session_database_secret
    session_id, secret, extra = identity_session_value.to_s.split(".", 3)
    unless extra.nil? && session_id == current_authorization_context.session_id && !secret.to_s.empty?
      raise ArgumentError, "authenticated Session secret is unavailable"
    end

    secret
  end

  def identity_session_credential
    return @identity_session_credential if defined?(@identity_session_credential)

    authorization = request.headers["Authorization"]
    @identity_session_credential = if !authorization.nil?
      scheme, value, extra = authorization.to_s.split(/\s+/, 3)
      if extra.nil? && scheme&.casecmp?("Bearer") && value.present?
        SessionCredential.new(value:, transport: :bearer)
      end
    elsif brand_operational_cookie_value.present?
      SessionCredential.new(
        value: brand_operational_cookie_value,
        transport: :cookie
      )
    end
  end

  def brand_operational_cookie_value
    cookies[identity_session_cookie_name].presence ||
      cookies[Rails.configuration.x.identity.legacy_workforce_session_cookie_name].presence
  end
end
