require "io/console"

append_physical_recovery_event = lambda do |audit_log, outcome, operator_reference:, reason:,
  root_identity_id: nil|
  now = Time.current.utc
  audit_log.append!(
    actor_type: "physical_console_operator",
    action: "platform.root.physical_pin_recovery.#{outcome}",
    target_type: "platform_root_identity",
    target_id: root_identity_id,
    outcome:,
    correlation_id: SecureRandom.uuid,
    policy_version: Identity::Infrastructure::Adapters::PinTotpPlatformRootAuthentication::POLICY_VERSION,
    metadata: {
      channel: "attached_console",
      host_platform: Gem.win_platform? ? "windows" : "non_windows_development",
      operator_reference:,
      reason:
    },
    occurred_at: now,
    recorded_at: now
  )
end

namespace :platform_root do
  desc "Reset the Platform Root PIN from an attached Windows/local console using the PIN Reset Key"
  task physical_pin_recovery: :environment do
    unless $stdin.tty? && $stdout.tty?
      abort "Physical recovery requires an attached interactive console."
    end
    unless ENV.fetch("AFTER_FOUR_PHYSICAL_RECOVERY", "") == "PIN_RESET"
      abort "Set AFTER_FOUR_PHYSICAL_RECOVERY=PIN_RESET for this one command invocation."
    end
    operator_reference = ENV.fetch("RECOVERY_OPERATOR_REFERENCE", "").strip.first(160)
    reason = ENV.fetch("RECOVERY_REASON", "").strip.first(500)
    if operator_reference.empty? || reason.empty?
      abort "RECOVERY_OPERATOR_REFERENCE and RECOVERY_REASON are required audit evidence."
    end

    print "Type PHYSICAL ROOT PIN RESET to continue: "
    abort "Physical recovery cancelled." unless $stdin.gets&.strip == "PHYSICAL ROOT PIN RESET"

    print "Root Account: "
    account_identifier = $stdin.gets&.strip
    print "PIN Reset Key: "
    pin_reset_key = $stdin.noecho(&:gets)&.strip
    puts
    print "New Root PIN: "
    new_pin = $stdin.noecho(&:gets)&.strip
    puts
    print "Confirm new Root PIN: "
    new_pin_confirmation = $stdin.noecho(&:gets)&.strip
    puts

    audit_log = PlatformAdministrationAuditLog.new
    authentication = PlatformRootIdentityComposition.authentication_use_case
    started = authentication.call(
      operation: :pin_reset_start,
      account_identifier:,
      pin_reset_key:
    )
    unless started.success?
      append_physical_recovery_event.call(
        audit_log,
        "denied",
        operator_reference:,
        reason:
      )
      abort "Physical recovery failed. Credentials were not accepted."
    end

    completed = nil
    ApplicationRecord.transaction do
      completed = authentication.call(
        operation: :pin_reset_complete,
        ceremony_id: started.payload.fetch(:ceremony_id),
        ceremony_token: started.payload.fetch(:ceremony_token),
        new_pin:,
        new_pin_confirmation:
      )
      if completed.success?
        append_physical_recovery_event.call(
          audit_log,
          "succeeded",
          operator_reference:,
          reason:,
          root_identity_id: completed.payload[:root_identity_id]
        )
      end
    end
    unless completed.success?
      append_physical_recovery_event.call(
        audit_log,
        "denied",
        operator_reference:,
        reason:,
        root_identity_id: started.payload[:root_identity_id]
      )
      abort "Physical recovery failed. The new PIN was not accepted."
    end

    begin
      PlatformRootSecurityNotificationRelay.new.call
    rescue StandardError => error
      Rails.logger.error(
        event: "platform_root_physical_recovery_notification_failed",
        error_class: error.class.name
      )
    end
    puts "Root PIN reset completed. All Root sessions were revoked; use PIN + TOTP to sign in."
  ensure
    account_identifier = pin_reset_key = new_pin = new_pin_confirmation = nil
    operator_reference = reason = nil
  end
end
