require "digest"

module IdentityPasswordRateLimiting
  extend ActiveSupport::Concern

  SECURITY_RATE_LIMIT_STORE = ::Platform::SecurityRateLimitStore.build
  PASSWORD_IDENTIFIER_FAILURE_LIMIT = 10
  PASSWORD_IP_FAILURE_LIMIT = 100
  PASSWORD_FAILURE_WINDOW = 5.minutes

  private

  def render_password_rate_limit_failure
    render_api_error(
      code: "rate_limited",
      message: "Quá nhiều lần xác thực tài khoản.",
      status: :too_many_requests,
      retryable: true
    )
  end

  def enforce_password_failure_limit!
    return unless password_failure_limit_reached?

    render_password_rate_limit_failure
  end

  def password_failure_limit_reached?
    SECURITY_RATE_LIMIT_STORE.read(password_identifier_failure_key) >=
      PASSWORD_IDENTIFIER_FAILURE_LIMIT ||
      SECURITY_RATE_LIMIT_STORE.read(password_ip_failure_key) >= PASSWORD_IP_FAILURE_LIMIT
  end

  def record_password_failure!
    identifier_failures = SECURITY_RATE_LIMIT_STORE.increment(
      password_identifier_failure_key,
      1,
      expires_in: PASSWORD_FAILURE_WINDOW
    )
    if identifier_failures > PASSWORD_IDENTIFIER_FAILURE_LIMIT
      return true
    end

    ip_failures = SECURITY_RATE_LIMIT_STORE.increment(
      password_ip_failure_key,
      1,
      expires_in: PASSWORD_FAILURE_WINDOW
    )
    ip_failures > PASSWORD_IP_FAILURE_LIMIT
  end

  def password_identifier_failure_key
    normalized_identifier = [ params[:brand_id], params[:username] ]
      .map { |value| value.to_s.strip.downcase }
      .join("\0")
    digest = Digest::SHA256.hexdigest(normalized_identifier)
    "#{request.remote_ip}:identity-password-identifier:#{digest}"
  end

  def password_ip_failure_key
    "#{request.remote_ip}:identity-password-ip"
  end
end
