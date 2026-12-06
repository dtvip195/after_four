require "io/console"

module PlatformRootRecoveryInput
  module_function

  def secret(prompt)
    $stdout.print(prompt)
    value = if $stdin.tty?
      $stdin.noecho(&:gets)
    else
      $stdin.gets
    end
    $stdout.puts if $stdin.tty?
    value.to_s.strip
  end

  def confirm_production!
    return unless Rails.env.production?
    return if ENV["CONFIRM_PLATFORM_ROOT_RECOVERY"] == "yes"

    abort "Set CONFIRM_PLATFORM_ROOT_RECOVERY=yes after completing the recovery checklist"
  end
end

namespace :platform_root do
  desc "Issue the one-time Platform Root bootstrap token"
  task issue_bootstrap: :environment do
    email = ENV.fetch("PLATFORM_ROOT_EMAIL")
    display_name = ENV.fetch("PLATFORM_ROOT_DISPLAY_NAME")
    if Rails.env.production? && ENV["CONFIRM_PLATFORM_ROOT_BOOTSTRAP"] != "yes"
      abort "Set CONFIRM_PLATFORM_ROOT_BOOTSTRAP=yes after completing the production ceremony checklist"
    end

    result = PlatformRootIdentityComposition.authentication_use_case.call(
      operation: :issue_bootstrap,
      email:,
      display_name:
    )
    abort "Platform Root bootstrap could not be issued" unless result.success?

    puts "Platform Root bootstrap token (shown once): #{result.payload.fetch(:bootstrap_token)}"
    puts "Expires at: #{result.payload.fetch(:expires_at).iso8601}"
  end

  namespace :recovery do
    desc "Lock Root and open a delayed recovery request using one custodian's offline code"
    task initiate: :environment do
      PlatformRootRecoveryInput.confirm_production!
      result = PlatformRootIdentityComposition.authentication_use_case.call(
        operation: :initiate_recovery,
        recovery_code: PlatformRootRecoveryInput.secret("Initiating custodian recovery code: "),
        reason: ENV.fetch("RECOVERY_REASON")
      )
      abort "Root recovery could not be initiated" unless result.success?

      puts "Recovery request: #{result.payload.fetch(:recovery_request_id)}"
      puts "Available at: #{result.payload.fetch(:available_at).iso8601}"
      puts "Expires at: #{result.payload.fetch(:expires_at).iso8601}"
    end

    desc "Record the second custodian's approval for a Root recovery request"
    task approve: :environment do
      PlatformRootRecoveryInput.confirm_production!
      result = PlatformRootIdentityComposition.authentication_use_case.call(
        operation: :approve_recovery,
        request_id: ENV.fetch("RECOVERY_REQUEST_ID"),
        recovery_code: PlatformRootRecoveryInput.secret("Approving custodian recovery code: ")
      )
      abort "Root recovery approval was rejected" unless result.success?

      puts "Second-custodian approval recorded. Wait for the recovery delay before authorization."
    end

    desc "Authorize a short-lived Root recovery enrollment token after the delay"
    task authorize: :environment do
      PlatformRootRecoveryInput.confirm_production!
      initiating_code = PlatformRootRecoveryInput.secret("Initiating custodian recovery code: ")
      approving_code = PlatformRootRecoveryInput.secret("Approving custodian recovery code: ")
      result = PlatformRootIdentityComposition.authentication_use_case.call(
        operation: :authorize_recovery,
        request_id: ENV.fetch("RECOVERY_REQUEST_ID"),
        initiating_code:,
        approving_code:
      )
      abort "Root recovery enrollment could not be authorized" unless result.success?

      puts "Recovery enrollment token (shown once): #{result.payload.fetch(:enrollment_token)}"
      puts "Expires at: #{result.payload.fetch(:expires_at).iso8601}"
    end

    desc "Cancel a failed or unauthorized recovery and restore the old Root factors"
    task cancel: :environment do
      PlatformRootRecoveryInput.confirm_production!
      initiating_code = PlatformRootRecoveryInput.secret("Initiating custodian recovery code: ")
      approving_code = PlatformRootRecoveryInput.secret("Approving custodian recovery code: ")
      result = PlatformRootIdentityComposition.authentication_use_case.call(
        operation: :cancel_recovery,
        request_id: ENV.fetch("RECOVERY_REQUEST_ID"),
        initiating_code:,
        approving_code:,
        reason: ENV.fetch("RECOVERY_REASON")
      )
      abort "Root recovery could not be cancelled" unless result.success?

      puts "Recovery cancelled. Old factors are restored; every prior session remains revoked."
    end
  end
end
