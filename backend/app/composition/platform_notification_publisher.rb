require "uri"

class PlatformNotificationPublisher
  Intent = Platform::Notifications::Domain::NotificationIntent
  EmailMessage = Platform::Notifications::Domain::EmailMessage
  Recipient = Platform::Notifications::Domain::Recipient

  def initialize(publisher: PlatformNotificationsComposition.publisher,
    configuration: Platform::NotificationEmailConfiguration.new)
    @publisher = publisher
    @configuration = configuration
  end

  def root_security(event:)
    copy = root_security_copy(event)
    return unless copy

    publish(
      recipient: Recipient.platform_root,
      source_event_key: "platform-event:#{event.id}",
      event_type: event.action,
      category: "root_security",
      severity: copy.fetch(:severity),
      title: copy.fetch(:title),
      body: copy.fetch(:body),
      action_path: "/platform/administration/audit",
      occurred_at: event.occurred_at,
      event_reference: event.id,
      email_lines: copy.fetch(:email_lines)
    )
  end

  def owner_invitation(invitation:, token:, source_event_key:)
    publish(
      recipient: Recipient.owner(id: invitation.owner_identity_id, email: invitation.email),
      source_event_key:,
      event_type: "owner.invitation.issued",
      category: "account_access",
      severity: "important",
      title: "Your AFTER FOUR Owner invitation",
      body: "An Owner invitation was issued for your exact account. The invitation expires at #{invitation.expires_at.utc.iso8601}.",
      action_path: "/owner/invitation",
      occurred_at: invitation.created_at,
      event_reference: invitation.id,
      email_lines: [
        "An invitation was issued for this exact Owner email address.",
        "It expires at #{invitation.expires_at.utc.iso8601}. If you did not expect this, do not use the link and contact the platform security operator."
      ],
      action_label: "Accept Owner invitation",
      action_url: token_url("/owner/invitation", token)
    )
  end

  def owner_recovery(owner:, grant:, token:, source_event_key:)
    publish(
      recipient: Recipient.owner(id: owner.id, email: owner.email),
      source_event_key:,
      event_type: "owner.recovery.issued",
      category: "account_security",
      severity: "critical",
      title: "Owner account recovery issued",
      body: "Recovery was issued for your exact Owner account. All prior Owner sessions were revoked.",
      action_path: "/owner/recovery",
      occurred_at: grant.created_at,
      event_reference: grant.id,
      email_lines: [
        "Recovery was issued for this exact Owner account and every prior Owner session was revoked.",
        "The recovery link expires at #{grant.expires_at.utc.iso8601}. If you did not expect this, contact the platform security operator immediately."
      ],
      action_label: "Recover Owner account",
      action_url: token_url("/owner/recovery", token)
    )
  end

  def owner_security_event(owner:, event:, title:, body:, severity: "important")
    publish(
      recipient: Recipient.owner(id: owner.id, email: owner.email),
      source_event_key: "platform-event:#{event.id}",
      event_type: event.action,
      category: "account_security",
      severity:,
      title:,
      body:,
      action_path: "/owner/administration",
      occurred_at: event.occurred_at,
      event_reference: event.id,
      email_lines: [ body, "If you did not expect this event, contact the platform security operator immediately." ]
    )
  end

  def owner_administration_event(owner:, source_event_key:, event_type:, title:, body:,
    event_reference:, occurred_at:, severity: "important", action_path: "/owner/administration")
    publish(
      recipient: Recipient.owner(id: owner.id, email: owner.email),
      source_event_key:,
      event_type:,
      category: "owner_administration",
      severity:,
      title:,
      body:,
      action_path:,
      occurred_at:,
      event_reference:,
      email_lines: [ body, "Review the current Brand Administration state before deciding." ]
    )
  end

  def root_administration_event(source_event_key:, event_type:, title:, body:,
    event_reference:, occurred_at:, severity: "important",
    action_path: "/platform/administration/support")
    publish(
      recipient: Recipient.platform_root,
      source_event_key:,
      event_type:,
      category: "platform_administration",
      severity:,
      title:,
      body:,
      action_path:,
      occurred_at:,
      event_reference:,
      email_lines: [ body, "Review the current Platform Administration state." ]
    )
  end

  def workforce_invitation(invitation:, token:, source_event_key:)
    publish(
      recipient: Recipient.workforce_invitee(
        invitation_id: invitation.id,
        email: invitation.email
      ),
      source_event_key:,
      event_type: "workforce.invitation.issued",
      category: "account_access",
      severity: "important",
      title: "Your AFTER FOUR workforce invitation",
      body: "A #{invitation.role_code.tr('_', ' ')} invitation was issued for your exact email account.",
      occurred_at: invitation.created_at,
      event_reference: invitation.id,
      email_lines: [
        "A #{invitation.role_code.tr('_', ' ')} invitation was issued for this exact email address.",
        "It expires at #{invitation.expires_at.utc.iso8601}. If you did not expect this, do not use the link and contact your Brand Owner."
      ],
      action_label: "Accept workforce invitation",
      action_url: token_url("/workforce/invitation", token)
    )
  end

  def workforce_recovery(user:, token:, source_event_key:)
    publish(
      recipient: Recipient.workforce(id: user.id, email: user.email),
      source_event_key:,
      event_type: "workforce.recovery.issued",
      category: "account_security",
      severity: "critical",
      title: "Workforce account recovery issued",
      body: "Recovery was issued for your exact workforce account. All prior sessions were revoked.",
      action_path: "/workforce/recovery",
      occurred_at: user.updated_at,
      event_reference: user.id,
      email_lines: [
        "Recovery was issued for this exact workforce account and every prior session was revoked.",
        "If you did not expect this, contact your Brand Owner immediately."
      ],
      action_label: "Recover workforce account",
      action_url: token_url("/workforce/recovery", token)
    )
  end

  def workforce_account_event(user:, source_event_key:, event_type:, title:, body:, severity: "important")
    publish(
      recipient: Recipient.workforce(id: user.id, email: user.email),
      source_event_key:,
      event_type:,
      category: "account_security",
      severity:,
      title:,
      body:,
      action_path: "/dashboard",
      occurred_at: user.updated_at,
      event_reference: source_event_key,
      email_lines: user.email.present? ? [
        body,
        "If you did not expect this change, contact your Brand Owner immediately."
      ] : nil
    )
  end

  private

  attr_reader :publisher, :configuration

  def publish(recipient:, source_event_key:, event_type:, category:, severity:, title:, body:,
    occurred_at:, event_reference:, email_lines:, action_path: nil, action_label: nil, action_url: nil)
    email_message = if email_lines
      EmailMessage.new(
        preheader: title,
        headline: title,
        body_lines: email_lines,
        action_label:,
        action_url:,
        event_reference: event_reference.to_s
      )
    end
    publisher.call(intent: Intent.new(
      recipient:,
      source_event_key:,
      event_type:,
      category:,
      severity:,
      title:,
      body:,
      action_path:,
      occurred_at:,
      metadata: { "event_reference" => event_reference.to_s },
      email_message:
    ))
  end

  def token_url(path, token)
    fragment = URI.encode_www_form(token: String(token))
    "#{configuration.application_url}#{path}##{fragment}"
  end

  def root_security_copy(event)
    request_reference = event.target_id || event.id
    case event.action
    when "platform.root.factor.added"
      { severity: "important", title: "Root security factor added",
        body: "A Platform Root factor was added.",
        email_lines: [ "A Platform Root security factor was added.", "Review event #{event.id} in the Platform audit log." ] }
    when "platform.root.factor.revoked"
      { severity: "critical", title: "Root security factor revoked",
        body: "A Platform Root factor was revoked and Root sessions were invalidated.",
        email_lines: [ "A Platform Root security factor was revoked.", "All affected Root sessions and assurances were invalidated. Review event #{event.id}." ] }
    when "platform.root.recovery_material.rotated"
      { severity: "critical", title: "Root recovery codes rotated",
        body: "Both offline Root recovery codes were rotated. No code is included in this notice.",
        email_lines: [ "Both offline Root recovery codes were rotated.", "This notice contains no recovery code. Verify separate custody against event #{event.id}." ] }
    when "platform.root.recovery.initiated"
      { severity: "critical", title: "Root total-factor recovery initiated",
        body: "Root recovery #{request_reference} was initiated and every prior Root session was invalidated.",
        email_lines: [ "Root total-factor recovery #{request_reference} was initiated.", "Every prior Root session and assurance was invalidated. This email cannot approve recovery." ] }
    when "platform.root.recovery.approved"
      { severity: "critical", title: "Root recovery received second-custodian approval",
        body: "Root recovery #{request_reference} received distinct second-custodian approval.",
        email_lines: [ "Root recovery #{request_reference} received distinct second-custodian approval.", "The positive delay and both offline codes are still required." ] }
    when "platform.root.recovery.enrollment_authorized"
      { severity: "critical", title: "Root recovery enrollment authorized",
        body: "Root recovery #{request_reference} authorized short-lived enrollment. No token is included.",
        email_lines: [ "Short-lived enrollment was authorized for Root recovery #{request_reference}.", "This notice intentionally excludes the enrollment token." ] }
    when "platform.root.recovery.factor_registered"
      activated = event.metadata.to_h["activated"] == true
      { severity: activated ? "critical" : "important",
        title: activated ? "Root recovery completed" : "Root recovery factor registered",
        body: activated ? "Root recovery #{request_reference} completed; old factors, sessions and codes are invalid." : "A replacement factor was registered for Root recovery #{request_reference}.",
        email_lines: [ activated ? "Root recovery #{request_reference} completed." : "A replacement factor was registered for Root recovery #{request_reference}.", activated ? "Old factors, sessions and recovery codes are invalid. Separate the new offline codes." : "Root remains locked until the replacement factor policy is satisfied." ] }
    when "platform.root.recovery.cancelled"
      { severity: "critical", title: "Root recovery cancelled",
        body: "Root recovery #{request_reference} was cancelled; partial replacements were revoked and prior sessions remain revoked.",
        email_lines: [ "Root recovery #{request_reference} was cancelled.", "Partial replacement factors were revoked, old factors were restored, and all prior sessions remain revoked." ] }
    when "platform.root.pin_reset.completed"
      { severity: "critical", title: "Root PIN reset completed",
        body: "The Platform Root PIN was reset and every prior Root session was revoked.",
        email_lines: [ "The Platform Root PIN was reset.", "Every prior Root session was revoked. Sign in again with the new PIN and current authenticator code." ] }
    when "platform.root.totp_recovery.completed"
      { severity: "critical", title: "Root authenticator recovery completed",
        body: "The Platform Root authenticator secret was replaced and every prior Root session was revoked.",
        email_lines: [ "The Platform Root authenticator secret was replaced.", "Every prior Root session was revoked. Sign in again with the existing PIN and the newly enrolled authenticator." ] }
    when "platform.root.session.revoked"
      { severity: "important", title: "Root session revoked",
        body: "A Platform Root session was revoked.",
        email_lines: [ "A Platform Root session was revoked.", "Review event #{event.id} if this was not expected." ] }
    end
  end
end
