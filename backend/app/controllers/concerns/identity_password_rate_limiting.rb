require "digest"

module IdentityPasswordRateLimiting
  extend ActiveSupport::Concern

  SECURITY_RATE_LIMIT_STORE = ::Platform::SecurityRateLimitStore.build
  PASSWORD_IDENTIFIER_FAILURE_LIMIT = 10
  PASSWORD_IP_FAILURE_LIMIT = 100
  PASSWORD_FAILURE_WINDOW = 5.minutes
  PASSWORD_BACKOFF_BASE_SECONDS = 2
  PASSWORD_BACKOFF_MAX_SECONDS = 60

  private

  def render_password_rate_limit_failure
    render_api_error(
      code: "rate_limited",
      message: nil,
      status: :too_many_requests,
      retryable: true,
      details: { retry_after_seconds: response.get_header("Retry-After").to_i }
    )
  end

  def enforce_password_failure_limit!
    return unless password_failure_limit_reached?

    render_password_rate_limit_failure
  end

  def password_failure_limit_reached?
    identifier_failures = SECURITY_RATE_LIMIT_STORE.read(password_identifier_failure_key)
    ip_failures = SECURITY_RATE_LIMIT_STORE.read(password_ip_failure_key)
    if identifier_failures >= PASSWORD_IDENTIFIER_FAILURE_LIMIT || ip_failures >= PASSWORD_IP_FAILURE_LIMIT
      response.set_header("Retry-After", password_retry_after(identifier_failures, ip_failures).to_s)
      return true
    end

    false
  end

  def record_password_failure!
    identifier_failures = SECURITY_RATE_LIMIT_STORE.increment(
      password_identifier_failure_key,
      1,
      expires_in: PASSWORD_FAILURE_WINDOW
    )
    if identifier_failures > PASSWORD_IDENTIFIER_FAILURE_LIMIT
      response.set_header("Retry-After", password_retry_after(identifier_failures, 0).to_s)
      return true
    end

    ip_failures = SECURITY_RATE_LIMIT_STORE.increment(
      password_ip_failure_key,
      1,
      expires_in: PASSWORD_FAILURE_WINDOW
    )
    response.set_header("Retry-After", password_retry_after(identifier_failures, ip_failures).to_s) if ip_failures > PASSWORD_IP_FAILURE_LIMIT
    ip_failures > PASSWORD_IP_FAILURE_LIMIT
  end

  def password_identifier_failure_key
    normalized_identifier = [ params[:brand_id], params[:username] ]
      .map { |value| value.to_s.strip.downcase }
      .join("\0")
    digest = Digest::SHA256.hexdigest(normalized_identifier)
    "identity-password-identifier:#{digest}"
  end

  def password_ip_failure_key
    "#{request.remote_ip}:identity-password-ip"
  end

  def password_retry_after(identifier_failures, ip_failures)
    failures = [ identifier_failures, ip_failures ].max
    [ PASSWORD_BACKOFF_BASE_SECONDS * (2 ** [ failures - PASSWORD_IDENTIFIER_FAILURE_LIMIT, 0 ].max), PASSWORD_BACKOFF_MAX_SECONDS ].min
  end
end
