module Identity::Application::Workflows::OwnerAdministrationWorkflow::WorkforceOperations
  def list_workforce(context:, brand_id: nil)
    membership_for!(context, brand_id)
    expire_workforce_invitations!
    expire_workforce_delegations!
    brand_ids = [ brand_id ]
    brand_ids &= [ brand_id ] if brand_id.present?
    {
      identities: workforce_identity.users(brand_ids:, limit: 500).map { |user| serialize_user(user) },
      invitations: workforce_access.invitations(brand_id:, limit: 200)
        .map { |invitation| serialize_workforce_invitation(invitation) },
      delegations: workforce_access.delegations(brand_id:, limit: 200)
        .map { |delegation| serialize_workforce_delegation(delegation) }
    }
  end

  def invite_workforce(context:, brand_id:, branch_id:, classification:,
    permission_profile_revision_id:, email:, username:)
    membership = membership_for!(context, brand_id)
    token = SecureRandom.urlsafe_base64(32)
    invitation = transaction_boundary.call do
      raise ArgumentError unless %w[manager staff].include?(classification)
      permission_revision!(context:, brand_id:, id: permission_profile_revision_id)
      active_branch = directory.branch_in_scope?(
        brand_id:, branch_id:, active_only: true, lock: true
      )
      onboarding_manager = classification == "manager" &&
        authorized_manager_onboarding_branch?(brand_id:, branch_id:, lock: true)
      unless active_branch || onboarding_manager
        raise KeyError, "Branch is not active or in authorized Manager onboarding"
      end
      record = workforce_access.create_invitation(attributes: {
        brand_id:, branch_id:,
        invited_by_owner_brand_assignment_id: membership.id,
        classification:, permission_profile_revision_id:,
        email: required_email(email), username: required_text(username, 100),
        token_digest: digest(token), status: "pending", expires_at: 72.hours.from_now
      })
      event = append_event!(context:, membership:, action: "owner.workforce.invitation_created",
        target_type: "workforce_access_invitation", target_id: record.id,
        metadata: { brand_id:, branch_id:, classification:, permission_profile_revision_id: })
      notification_publisher.workforce_invitation(
        invitation: record, token:, source_event_key: "platform-event:#{event.id}"
      )
      record
    end
    { invitation: serialize_workforce_invitation(invitation), delivery_token: token }
  end

  def transition_workforce(context:, brand_id:, user_id:, status:, reason:)
    membership = membership_for!(context, brand_id)
    raise ArgumentError unless %w[suspended deactivated].include?(status)
    user = transaction_boundary.call do
      now = Time.current
      required_text(reason, 160)
      transition = workforce_identity.transition_access(
        user_id:, brand_ids: [ brand_id ], status:,
        owner_assignment_id: membership.id, now:
      ) || raise(KeyError, "active workforce User not found")
      workforce_access.terminate_assignments(
        brand_id: transition.user.brand_id,
        employee_ids: transition.employee_ids,
        approval_reference: transition.approval_reference,
        actor_reference: membership.id,
        now:
      )
      record = transition.user
      event = append_event!(context:, membership:, action: "owner.workforce.account_#{status}",
        target_type: "workforce_user", target_id: record.id, outcome: "revoked",
        metadata: { brand_id: record.brand_id, reason: required_text(reason, 160) })
      notification_publisher.workforce_account_event(
        user: record,
        source_event_key: "platform-event:#{event.id}",
        event_type: "workforce.account.#{status}",
        title: I18n.t("notifications.success.workforce_#{status}_title"),
        body: I18n.t("notifications.success.workforce_#{status}_body"),
        severity: "critical"
      )
      record
    end
    { user: serialize_user(user) }
  end

  def cancel_workforce_invitation(context:, brand_id:, id:, reason:)
    membership = membership_for!(context, brand_id)
    invitation = transaction_boundary.call do
      record = workforce_access.cancel_invitation(
        id:, brand_id:, now: Time.current
      ) || raise(KeyError, "pending workforce invitation not found")
      append_event!(context:, membership:, action: "owner.workforce.invitation_cancelled",
        target_type: "workforce_access_invitation", target_id: record.id, outcome: "revoked",
        metadata: { brand_id:, reason: required_text(reason, 160) })
      record
    end
    { invitation: serialize_workforce_invitation(invitation) }
  end

  def create_workforce_delegation(context:, brand_id:, branch_id:,
    manager_user_id:, permission_profile_revision_id:, duration_hours: 720)
    membership = membership_for!(context, brand_id)
    delegation = transaction_boundary.call do
      unless directory.branch_in_scope?(brand_id:, branch_id:, lock: true)
        raise KeyError, "Branch is not active in the Brand and Brand"
      end
      now = Time.current
      permission_revision!(context:, brand_id:, id: permission_profile_revision_id)
      unless workforce_identity.active_manager?(
        user_id: manager_user_id, brand_id:, branch_id:, now:
      )
        raise ArgumentError, "Manager lacks active Branch membership with workforce invitation authority"
      end

      record = workforce_access.create_delegation(attributes: {
        brand_id:, branch_id:, manager_user_id:,
        permission_profile_revision_id:,
        granted_by_owner_brand_assignment_id: membership.id,
        status: "active",
        expires_at: now + [ [ Integer(duration_hours), 1 ].max, 2_160 ].min.hours
      })
      append_event!(context:, membership:, action: "owner.workforce.delegation_created",
        target_type: "workforce_invitation_delegation", target_id: record.id,
        metadata: { brand_id:, branch_id:, manager_user_id:, permission_profile_revision_id: })
      record
    end
    { delegation: serialize_workforce_delegation(delegation) }
  end

  def revoke_workforce_delegation(context:, brand_id:, id:, reason:)
    membership = membership_for!(context, brand_id)
    delegation = transaction_boundary.call do
      record = workforce_access.revoke_delegation(
        id:, brand_id:, reason: required_text(reason, 160), now: Time.current
      ) || raise(KeyError, "active workforce invitation delegation not found")
      append_event!(context:, membership:, action: "owner.workforce.delegation_revoked",
        target_type: "workforce_invitation_delegation", target_id: record.id,
        outcome: "revoked", metadata: { brand_id: })
      record
    end
    { delegation: serialize_workforce_delegation(delegation) }
  end

  def issue_workforce_recovery(context:, brand_id:, user_id:, reason:,
    owner_assurance_reference:, owner_assurance_intent_digest:)
    membership = membership_for!(context, brand_id)
    recovery = transaction_boundary.call do
      result = workforce_identity.issue_recovery(
        user_id:, brand_ids: [ brand_id ], brand_id:,
        owner_identity_id: context.owner_identity_id,
        owner_session_id: context.session_id,
        assurance_reference: owner_assurance_reference,
        command_intent_digest: owner_assurance_intent_digest,
        now: Time.current
      ) || raise(KeyError, "active workforce User not found")
      record = result.user
      event = append_event!(context:, membership:, action: "owner.workforce.recovery_issued",
        target_type: "workforce_user", target_id: record.id, outcome: "approved",
        metadata: { brand_id: record.brand_id, reason: required_text(reason, 160) })
      notification_publisher.workforce_recovery(
        user: record, token: result.delivery_token,
        source_event_key: "platform-event:#{event.id}"
      )
      result
    end
    { user: serialize_user(recovery.user), delivery_token: recovery.delivery_token }
  end

  private

  def authorized_manager_onboarding_branch?(brand_id:, branch_id:, lock:)
    directory.branch_in_scope?(
      brand_id:, branch_id:, active_only: false, lock:
    ) && branch_onboarding.manager_assignment_allowed?(branch_id:, brand_id:)
  end

  def expire_workforce_invitations!
    workforce_access.expire_invitations(now: Time.current)
  end

  def expire_workforce_delegations!
    workforce_access.expire_delegations(now: Time.current)
  end

  def required_email(value)
    email = required_text(value, 254).downcase
    raise ArgumentError unless URI::MailTo::EMAIL_REGEXP.match?(email)
    email
  end

  def digest(value)
    Digest::SHA256.hexdigest(value.to_s)
  end

  def serialize_user(user)
    { id: user.id, brand_id: user.brand_id, username: user.username,
      email: user.email, status: user.status,
      memberships: user.memberships.map { |membership| {
        id: membership.id, brand_id: membership.brand_id, branch_id: membership.branch_id,
        permission_profile_revision_id: membership.permission_profile_revision_id,
        permission_profile_name: membership.permission_profile_name,
        permission_profile_version: membership.permission_profile_version,
        status: membership.status, assigned_at: membership.assigned_at,
        ended_at: membership.ended_at
      } } }
  end

  def serialize_workforce_invitation(invitation)
    { id: invitation.id, brand_id: invitation.brand_id, branch_id: invitation.branch_id,
      classification: invitation.classification,
      permission_profile_revision_id: invitation.permission_profile_revision_id,
      email: invitation.email, username: invitation.username,
      status: invitation.status, expires_at: invitation.expires_at, accepted_at: invitation.accepted_at,
      issued_by_user_id: invitation.issued_by_user_id,
      invitation_delegation_id: invitation.invitation_delegation_id }
  end

  def serialize_workforce_delegation(delegation)
    { id: delegation.id, brand_id: delegation.brand_id, branch_id: delegation.branch_id,
      manager_user_id: delegation.manager_user_id, status: delegation.status,
      permission_profile_revision_id: delegation.permission_profile_revision_id,
      granted_by_owner_brand_assignment_id: delegation.granted_by_owner_brand_assignment_id,
      expires_at: delegation.expires_at, revoked_at: delegation.revoked_at }
  end

  def permission_revision!(context:, brand_id:, id:)
    result = permission_settings.call(operation: :directory, context:)
    revision = result.payload.fetch(:published_revisions, []).find do |candidate|
      candidate.fetch(:id) == id && candidate.fetch(:brand_id) == brand_id
    end if result.success?
    raise KeyError, "published Permission Profile revision not found" unless revision

    revision
  end
end
