require "json"
require "rotp"

abort "Platform Administration E2E support requires the test environment" unless Rails.env.test?

case ARGV.fetch(0, "seed")
when "seed"
  if Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.exists?
    abort "Platform Root already exists; use a fresh disposable E2E database"
  end

  result = PlatformRootIdentityComposition.authentication_use_case.call(
    operation: :issue_bootstrap,
    email: "root-e2e@example.test",
    display_name: "Platform Root E2E"
  )
  abort "Platform Root bootstrap seed failed" unless result.success?

  puts "E2E_PLATFORM_FIXTURE=#{JSON.generate({
    bootstrap_token: result.payload.fetch(:bootstrap_token)
  })}"
when "totp-code"
  input = JSON.parse($stdin.read)
  code = ROTP::TOTP.new(
    input.fetch("secret"),
    issuer: Identity::Infrastructure::Adapters::PinTotpPlatformRootAuthentication::TOTP_ISSUER,
    digits: 6,
    interval: 30
  ).now
  puts "E2E_TOTP=#{JSON.generate({ code: })}"
when "fresh-root-totp"
  root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.find_by!(
    singleton_key: 1,
    status: "active"
  )
  # Focused specs prove replay protection. This test-only reset lets one browser
  # journey exercise several separate step-up commands without 30-second sleeps.
  root.update_columns(totp_last_consumed_step: nil, updated_at: Time.current)
  code = ROTP::TOTP.new(
    root.totp_secret,
    issuer: Identity::Infrastructure::Adapters::PinTotpPlatformRootAuthentication::TOTP_ISSUER,
    digits: 6,
    interval: 30
  ).now
  puts "E2E_TOTP=#{JSON.generate({ code: })}"
else
  abort "Unknown Platform Administration E2E operation"
end
