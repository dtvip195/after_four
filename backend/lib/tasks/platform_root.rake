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

  desc "Migration only: resume the legacy WebAuthn bootstrap for an existing pending Root"
  task "migration:webauthn:resume_bootstrap" => :environment do
    abort "Platform Root bootstrap resume is not available in Production" if Rails.env.production?

    expected_database = ENV.fetch("EXPECTED_DATABASE")
    actual_database = ActiveRecord::Base.connection_db_config.database.to_s
    abort "Expected database does not match the connected database" unless actual_database == expected_database
    unless ENV["CONFIRM_PLATFORM_ROOT_BOOTSTRAP_RESUME"] == expected_database
      abort "Set CONFIRM_PLATFORM_ROOT_BOOTSTRAP_RESUME to the exact expected database name"
    end

    root_identity_id = ENV.fetch("PLATFORM_ROOT_ID")
    lifetime_seconds = Integer(ENV.fetch("BOOTSTRAP_RESUME_LIFETIME_SECONDS", "900"), 10)
    terminal = PlatformRootBootstrapResumeTerminal.new
    begin
      terminal.confirm!(
        database_name: actual_database,
        root_identity_id:,
        lifetime_seconds:
      )
    rescue PlatformRootBootstrapResumeTerminal::NonInteractiveError,
      PlatformRootBootstrapResumeTerminal::ConfirmationError => error
      abort error.message
    end

    result = PlatformRootIdentityComposition.authentication_use_case.call(
      operation: :resume_bootstrap,
      root_identity_id:,
      expected_active_factor_count: Integer(ENV.fetch("EXPECTED_ACTIVE_FACTOR_COUNT"), 10),
      expected_qualifying_factor_count: Integer(ENV.fetch("EXPECTED_QUALIFYING_FACTOR_COUNT"), 10),
      reason: ENV.fetch("BOOTSTRAP_RESUME_REASON"),
      authorization_reference: ENV.fetch("OWNER_AUTHORIZATION_REFERENCE"),
      lifetime_seconds:
    )
    abort "Platform Root bootstrap resume was denied" unless result.success?

    puts "Existing Platform Root: #{result.payload.fetch(:root_identity_id)}"
    puts "Persisted active factors: #{result.payload.fetch(:factor_count)}"
    puts "Next registration: Factor #{result.payload.fetch(:next_factor_ordinal)}"
    terminal.deliver!(
      token: result.payload.fetch(:bootstrap_token),
      expires_at: result.payload.fetch(:expires_at)
    )
  end

  namespace :migration do
    namespace :webauthn do
      namespace :recovery do
        desc "Migration only: open a legacy WebAuthn custodian recovery request"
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

        desc "Migration only: approve a legacy WebAuthn custodian recovery request"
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

        desc "Migration only: authorize legacy WebAuthn recovery enrollment"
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

        desc "Migration only: cancel a legacy WebAuthn recovery request"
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
  end
end
