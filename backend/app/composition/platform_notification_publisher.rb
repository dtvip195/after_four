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
      title: notification_text("owner_invitation_issued_title"),
      body: notification_text("owner_invitation_issued_body", expires_at: invitation.expires_at.utc.iso8601),
      action_path: "/owner/invitation",
      occurred_at: invitation.created_at,
      event_reference: invitation.id,
      email_lines: [
        notification_text("owner_invitation_email_recipient"),
        notification_text("owner_invitation_email_expiry", expires_at: invitation.expires_at.utc.iso8601)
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
      title: notification_text("owner_recovery_issued_title"),
      body: notification_text("owner_recovery_issued_body"),
      action_path: "/owner/recovery",
      occurred_at: grant.created_at,
      event_reference: grant.id,
      email_lines: [
        notification_text("owner_recovery_email_recipient"),
        notification_text("owner_recovery_email_expiry", expires_at: grant.expires_at.utc.iso8601)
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
      email_lines: [ body, notification_text("owner_security_email_warning") ]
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
      email_lines: [ body, notification_text("owner_administration_email_instruction") ]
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
      email_lines: [ body, notification_text("root_administration_email_instruction") ]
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
      title: notification_text("workforce_invitation_issued_title"),
      body: notification_text("workforce_invitation_issued_body", role: invitation.role_code.tr("_", " ")),
      occurred_at: invitation.created_at,
      event_reference: invitation.id,
      email_lines: [
        notification_text("workforce_invitation_email_recipient", role: invitation.role_code.tr("_", " ")),
        notification_text("workforce_invitation_email_expiry", expires_at: invitation.expires_at.utc.iso8601)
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
      title: notification_text("workforce_recovery_issued_title"),
      body: notification_text("workforce_recovery_issued_body"),
      action_path: "/workforce/recovery",
      occurred_at: user.updated_at,
      event_reference: user.id,
      email_lines: [
        notification_text("workforce_recovery_email_recipient"),
        notification_text("workforce_recovery_email_warning")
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
        notification_text("workforce_security_email_warning")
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

  def notification_text(key, **interpolations)
    I18n.t("notifications.success.#{key}", **interpolations)
  end

  def root_security_copy(event)
    request_reference = event.target_id || event.id
    case event.action
    when "platform.root.factor.added"
      { severity: "important", title: notification_text("root_factor_added_title"),
        body: notification_text("root_factor_added_body"),
        email_lines: [ notification_text("root_factor_added_body"), notification_text("root_factor_added_email_audit", event_id: event.id) ] }
    when "platform.root.factor.revoked"
      { severity: "critical", title: notification_text("root_factor_revoked_title"),
        body: notification_text("root_factor_revoked_body"),
        email_lines: [ notification_text("root_factor_revoked_email_summary"), notification_text("root_factor_revoked_email_audit", event_id: event.id) ] }
    when "platform.root.recovery_material.rotated"
      { severity: "critical", title: notification_text("root_recovery_material_rotated_title"),
        body: notification_text("root_recovery_material_rotated_body"),
        email_lines: [ notification_text("root_recovery_material_rotated_email_summary"), notification_text("root_recovery_material_rotated_email_audit", event_id: event.id) ] }
    when "platform.root.recovery.initiated"
      { severity: "critical", title: notification_text("root_recovery_initiated_title"),
        body: notification_text("root_recovery_initiated_body", request_reference:),
        email_lines: [ notification_text("root_recovery_initiated_email_summary", request_reference:), notification_text("root_recovery_initiated_email_warning") ] }
    when "platform.root.recovery.approved"
      { severity: "critical", title: notification_text("root_recovery_approved_title"),
        body: notification_text("root_recovery_approved_body", request_reference:),
        email_lines: [ notification_text("root_recovery_approved_body", request_reference:), notification_text("root_recovery_approved_email_requirement") ] }
    when "platform.root.recovery.enrollment_authorized"
      { severity: "critical", title: notification_text("root_recovery_enrollment_authorized_title"),
        body: notification_text("root_recovery_enrollment_authorized_body", request_reference:),
        email_lines: [ notification_text("root_recovery_enrollment_authorized_email_summary", request_reference:), notification_text("root_recovery_enrollment_authorized_email_warning") ] }
    when "platform.root.recovery.factor_registered"
      activated = event.metadata.to_h["activated"] == true
      { severity: activated ? "critical" : "important",
        title: notification_text(activated ? "root_recovery_completed_title" : "root_recovery_factor_registered_title"),
        body: notification_text(activated ? "root_recovery_completed_body" : "root_recovery_factor_registered_body", request_reference:),
        email_lines: [ notification_text(activated ? "root_recovery_completed_email_summary" : "root_recovery_factor_registered_email_summary", request_reference:), notification_text(activated ? "root_recovery_completed_email_instruction" : "root_recovery_factor_registered_email_instruction") ] }
    when "platform.root.recovery.cancelled"
      { severity: "critical", title: notification_text("root_recovery_cancelled_title"),
        body: notification_text("root_recovery_cancelled_body", request_reference:),
        email_lines: [ notification_text("root_recovery_cancelled_email_summary", request_reference:), notification_text("root_recovery_cancelled_email_instruction") ] }
    when "platform.root.pin_reset.completed"
      { severity: "critical", title: notification_text("root_pin_reset_title"),
        body: notification_text("root_pin_reset_body"),
        email_lines: [ notification_text("root_pin_reset_email_summary"), notification_text("root_pin_reset_email_instruction") ] }
    when "platform.root.totp_recovery.completed"
      { severity: "critical", title: notification_text("root_totp_recovery_title"),
        body: notification_text("root_totp_recovery_body"),
        email_lines: [ notification_text("root_totp_recovery_email_summary"), notification_text("root_totp_recovery_email_instruction") ] }
    when "platform.root.session.revoked"
      { severity: "important", title: notification_text("root_session_revoked_title"),
        body: notification_text("root_session_revoked_body"),
        email_lines: [ notification_text("root_session_revoked_body"), notification_text("root_session_revoked_email_audit", event_id: event.id) ] }
    end
  end
end
