require "digest"
require "securerandom"

class PlatformAdministrationRepository
  include Platform::Administration::Application::Ports::AdministrationRepository

  Error = Platform::Administration::Application::Errors
  POLICY_VERSION = "platform-administration-v1"
  ROOT_AUTHENTICATION_POLICY_VERSION = "root-pin-totp-v1"

  def initialize(notification_publisher: PlatformNotificationPublisher.new,
    notification_health: PlatformNotificationsComposition.delivery_health,
    notification_store: PlatformNotificationsComposition.store,
    governance_lifecycle: nil,
    directory: OrganizationPlatformDirectoryComposition.use_case,
    identity_gateway: IdentityAdministrationComposition.gateway,
    invitation_reconciliation: OwnerInvitationReconciliation.new,
    governance_repository: IdentityAdministrationComposition.governance_repository,
    support_access: PlatformAdministrationPersistenceComposition.support_access,
    audit_trail: PlatformAdministrationPersistenceComposition.audit_trail,
    target_directory: PlatformAdministrationPersistenceComposition.target_directory,
    transaction_boundary: PlatformAdministrationPersistenceComposition.transaction_boundary)
    @notification_publisher = notification_publisher
    @notification_health = notification_health
    @notification_store = notification_store
    @governance_lifecycle = governance_lifecycle || OwnerGovernanceLifecycle.new(
      notification_publisher:
    )
    @directory = directory
    @identity_gateway = identity_gateway
    @invitation_reconciliation = invitation_reconciliation
    @governance_repository = governance_repository
    @support_access = support_access
    @audit_trail = audit_trail
    @target_directory = target_directory
    @transaction_boundary = transaction_boundary
  end

  def call(operation:, context:, input:)
    public_send(operation, context:, **input)
  rescue Platform::Administration::Application::Ports::TransactionBoundary::NotFound
    raise Error::NotFound
  rescue KeyError
    raise Error::NotFound
  rescue Platform::Administration::Application::Ports::TransactionBoundary::Conflict
    raise Error::Conflict
  rescue Platform::Administration::Application::Ports::TransactionBoundary::InvalidInput
    raise Error::InvalidInput
  rescue Platform::Notifications::Application::Errors::DeliveryUnavailable
    raise Error::DependencyUnavailable
  end

  def overview(context:)
    directory_counts = directory.counts
    identity_counts = identity_gateway.platform_counts(
      organization_ids: directory.all_organization_ids
    )
    {
      counts: {
        brands: directory_counts.fetch(:brands),
        organizations: directory_counts.fetch(:organizations),
        branches: directory_counts.fetch(:branches),
        active_owners: identity_counts.fetch(:active_owners),
        pending_owner_invitations: identity_counts.fetch(:pending_owner_invitations),
        active_root_sessions: identity_gateway.active_root_session_count(now: Time.current),
        open_support_requests: support_access.open_count
      },
      recent_events: serialize_events(audit_trail.recent(limit: 10)),
      root_identity_id: context.root_identity_id
    }
  end

  def list_brands(context:, query: nil, status: nil)
    { brands: directory.list_brands(query:, status:, limit: 200).map { |brand| serialize_brand(brand) } }
  end

  def show_brand(context:, id:)
    brand = find_brand(id)
    assignments = target_directory.assignments_for_brand(brand_id: brand.id)
    {
      brand: serialize_brand(brand),
      owner_assignments: assignments.map do |assignment|
        serialize_owner_assignment(assignment).merge(
          owner: serialize_owner_identity(assignment.owner_identity)
        )
      end,
      available_owners: target_directory.available_owners
        .map { |owner| serialize_owner_identity(owner) },
      historical_organizations: directory.list_organizations(brand_id: brand.id)
        .map { |organization| serialize_organization(organization) },
      historical_memberships: owners_for(brand.id)
    }
  end

  def create_brand(context:, name:, slug:)
    brand = transaction_boundary.call do
      created_brand = target_directory.create_brand(
        name: required_text(name, 200),
        slug: normalized_slug(slug)
      )
      event = append_event!(context:, action: "platform.brand.created", target_type: "brand",
        target_id: created_brand.id, metadata: { hierarchy: "brand_direct" })
      notification_publisher.root_administration_event(
        source_event_key: "platform-event:#{event.id}",
        event_type: event.action,
        title: I18n.t("notifications.success.brand_created_title"),
        body: I18n.t("notifications.success.brand_created_body", brand_name: created_brand.name),
        event_reference: created_brand.id,
        occurred_at: event.occurred_at,
        action_path: "/platform/administration/brands"
      )
      created_brand
    end
    { brand: serialize_brand(directory.find_brand(id: brand.id)) }
  end

  def create_owner(context:, owner_id:, owner_name:, password:, password_confirmation:)
    owner = transaction_boundary.call do
      code = required_owner_code(owner_id)
      normalized_password = required_password(password, password_confirmation)
      record = target_directory.create_owner(
        owner_code: code,
        display_name: required_text(owner_name, 120),
        password: normalized_password
      )
      append_event!(
        context:,
        action: "platform.owner.created",
        target_type: "owner_identity",
        target_id: record.id,
        metadata: { owner_code: record.owner_code, brand_assignment: nil }
      )
      record
    end
    { owner: serialize_owner_identity(owner) }
  end

  def assign_owner_to_brand(context:, id:, owner_identity_id:)
    assignment = transaction_boundary.call do
      record = target_directory.assign_owner(
        brand_id: id,
        owner_identity_id:,
        assigned_by_id: context.root_identity_id
      )
      raise Error::NotFound unless record
      raise Error::Conflict if record == :already_assigned
      append_event!(
        context:,
        action: "platform.owner.brand_assigned",
        target_type: "owner_brand_assignment",
        target_id: record.id,
        metadata: { owner_identity_id: record.owner_identity_id, brand_id: record.brand_id }
      )
      record
    end
    { assignment: serialize_owner_assignment(assignment) }
  end

  def update_brand(context:, id:, name: nil, slug: nil)
    brand = transaction_boundary.call do
      record = find_brand(id, lock: true)
      attributes = {}
      attributes[:name] = required_text(name, 200) if name
      attributes[:slug] = normalized_slug(slug) if slug
      raise Error::InvalidInput if attributes.empty?

      record = directory.update_brand(id: record.id, **attributes)
      append_event!(context:, action: "platform.brand.updated", target_type: "brand",
        target_id: record.id, metadata: { fields: attributes.keys })
      record
    end
    { brand: serialize_brand(brand) }
  end

  def transition_brand(context:, id:, status:)
    brand = transaction_boundary.call do
      record = find_brand(id, lock: true)
      record = directory.transition_brand(id: record.id, status:)
      append_event!(context:, action: "platform.brand.status_changed", target_type: "brand",
        target_id: record.id, metadata: { status: record.status })
      record
    end
    { brand: serialize_brand(brand) }
  end

  def list_owners(context:, brand_id: nil)
    scope = target_directory.owners(brand_id: brand_id.presence, limit: 300)
    {
      owners: scope.map do |owner|
        serialize_owner_identity(owner).merge(
          assignment: owner.brand_assignment && serialize_owner_assignment(owner.brand_assignment)
        )
      end,
      historical_memberships: identity_gateway.owner_memberships(brand_id:, limit: 300)
        .map { |membership| serialize_owner_membership(membership) },
      proposals: governance_repository.list_proposals(brand_id:, limit: 200)
        .map { |proposal| serialize_owner_proposal(proposal) }
    }
  end

  def decide_owner_governance(context:, id:, decision:, reason:)
    now = Time.current
    candidate = governance_repository.proposal(id:)
    if candidate&.status == "awaiting_root" && candidate.expires_at <= now
      governance_lifecycle.resolve!(candidate, now:)
      raise Error::Conflict
    end

    proposal = transaction_boundary.call do
      record = governance_repository.proposal(id:, lock: true)
      unless record&.status == "awaiting_root" && record.root_countersign_required
        raise Error::NotFound
      end
      raise Error::InvalidInput unless %w[approve reject].include?(decision)
      raise Error::Conflict if record.expires_at <= now

      governance_repository.create_decision(attributes: {
        proposal_id: record.id,
        decider_type: "platform_root",
        decider_id: context.root_identity_id,
        decision:,
        reason: required_text(reason, 2_000),
        authentication_session_id: context.session_id,
        assurance_level: "root_step_up",
        decided_at: now
      })
      governance_lifecycle.resolve!(record, now:)
      record = governance_repository.proposal(id: record.id)
      event = append_event!(context:, action: "platform.owner.governance.countersigned",
        target_type: "owner_membership_proposal", target_id: record.id,
        outcome: decision == "approve" ? "approved" : "denied",
        metadata: { brand_id: record.brand_id, decision: })
      notification_ids = notify_governance_participants!(
        proposal: record,
        event:,
        title: I18n.t("notifications.success.governance_root_countersigned_title"),
        body: I18n.t("notifications.success.governance_root_countersigned_body", decision:, status: record.status)
      )
      append_proposal_notification_ids!(record, notification_ids)
      record
    end
    { proposal: serialize_owner_proposal(governance_repository.proposal(id: proposal.id)) }
  end

  def update_owner_identity(context:, id:, display_name: nil, status: nil)
    owner = transaction_boundary.call do
      record = identity_gateway.owner_identity(id:, lock: true) || raise(Error::NotFound)
      attributes = {}
      attributes[:display_name] = required_text(display_name, 120) if display_name.present?
      if status.present?
        raise Error::InvalidInput unless %w[active suspended revoked].include?(status)
        if status == "revoked" && identity_gateway.owner_has_active_membership?(
          owner_identity_id: record.id
        )
          raise Error::Conflict
        end
        raise Error::Conflict if record.status == "revoked" && status != "revoked"
        attributes[:status] = status
        attributes[:suspended_at] = status == "suspended" ? Time.current : nil
        attributes[:revoked_at] = Time.current if status == "revoked"
      end
      raise Error::InvalidInput if attributes.empty?

      record = identity_gateway.update_owner_identity(id: record.id, attributes:)
      if %w[suspended revoked].include?(status)
        identity_gateway.revoke_owner_access(
          id: record.id,
          reason: "owner_identity_#{status}",
          now: Time.current
        )
      end
      append_event!(context:, action: "platform.owner.identity_updated",
        target_type: "owner_identity", target_id: record.id,
        metadata: { status: record.status, display_name_changed: display_name.present? })
      record
    end
    { owner: serialize_owner_identity(owner) }
  end

  def issue_owner_recovery(context:, id:, reason:)
    raw_token = SecureRandom.urlsafe_base64(32)
    owner = nil
    grant = transaction_boundary.call do
      owner = identity_gateway.owner_identity(id:, lock: true)
      raise Error::NotFound unless owner&.status == "active"
      unless identity_gateway.owner_has_active_membership?(owner_identity_id: owner.id)
        raise Error::Conflict
      end
      now = Time.current
      identity_gateway.revoke_ready_recovery_grants(owner_identity_id: owner.id, now:)
      record = identity_gateway.create_owner_recovery_grant(
        owner_identity_id: owner.id,
        root_identity_id: context.root_identity_id,
        reason: required_text(reason, 2_000),
        token_digest: digest(raw_token),
        expires_at: now + 30.minutes
      )
      identity_gateway.revoke_owner_access(
        id: owner.id,
        reason: "owner_recovery_issued",
        now:
      )
      event = append_event!(context:, action: "platform.owner.recovery_issued",
        target_type: "owner_recovery_grant", target_id: record.id,
        outcome: "approved", metadata: { owner_identity_id: owner.id, expires_at: record.expires_at.iso8601 })
      notification_publisher.owner_recovery(
        owner:,
        grant: record,
        token: raw_token,
        source_event_key: "platform-event:#{event.id}"
      )
      record
    end
    {
      recovery_grant: { id: grant.id, owner_identity_id: grant.owner_identity_id,
                        status: grant.status, expires_at: grant.expires_at },
      delivery_token: raw_token
    }
  end

  def invite_initial_owner(context:, brand_id:, email:, display_name:)
    invitation_reconciliation.reconcile_due!(brand_id:)
    token = SecureRandom.urlsafe_base64(32)
    invitation = transaction_boundary.call do
      brand = find_brand(brand_id, lock: true)
      if identity_gateway.initial_membership_exists?(brand_id: brand.id)
        raise Error::Conflict
      end

      normalized_email = required_email(email)
      owner = identity_gateway.owner_identity_by_email(email: normalized_email)
      unless owner
        owner = identity_gateway.create_owner_identity(
          email: normalized_email,
          display_name: required_text(display_name, 120),
          status: "invited"
        )
      end
      if owner.status == "revoked"
        raise Error::Conflict
      end

      policy = current_policy
      invite = identity_gateway.create_initial_invitation_and_membership(
        brand_id: brand.id,
        owner_identity_id: owner.id,
        email: owner.email,
        token_digest: digest(token),
        root_identity_id: context.root_identity_id,
        policy_version: policy.version,
        expires_at: 72.hours.from_now
      )
      event = append_event!(context:, action: "platform.owner.initial_invitation_created",
        target_type: "owner_invitation", target_id: invite.id,
        metadata: { brand_id: brand.id, owner_identity_id: owner.id })
      notification_publisher.owner_invitation(
        invitation: invite,
        token:,
        source_event_key: "platform-event:#{event.id}"
      )
      notification_publisher.root_administration_event(
        source_event_key: "platform-event:#{event.id}",
        event_type: event.action,
        title: I18n.t("notifications.success.initial_owner_invitation_title"),
        body: I18n.t("notifications.success.initial_owner_invitation_body", brand_name: brand.name),
        event_reference: invite.id,
        occurred_at: event.occurred_at,
        action_path: "/platform/administration/owners"
      )
      invite
    end
    {
      invitation: serialize_owner_invitation(invitation),
      delivery_token: token
    }
  end

  def reissue_owner_invitation_token(context:, id:, brand_id:, owner_identity_id:, reason:,
    step_up_assurance_reference:)
    token = SecureRandom.urlsafe_base64(32)
    rotated = transaction_boundary.call do
      now = Time.current
      result = identity_gateway.reissue_owner_invitation_token(
        invitation_id: id,
        expected_brand_id: brand_id,
        expected_owner_identity_id: owner_identity_id,
        token_digest: digest(token),
        now:
      )
      raise Error::Conflict unless result

      delivery_id = notification_store.supersede_pending_owner_invitation_delivery(
        event_reference: id,
        now:
      )
      raise Error::Conflict unless delivery_id

      invitation = result.fetch(:invitation)
      append_event!(
        context:,
        action: "platform.owner.invitation_token_reissued",
        target_type: "owner_invitation",
        target_id: invitation.id,
        metadata: {
          invitation_id: invitation.id,
          brand_id: invitation.brand_id,
          owner_identity_id: invitation.owner_identity_id,
          membership_id: result.fetch(:membership_id),
          membership_generation: result.fetch(:membership_generation),
          previous_token_generation: result.fetch(:previous_token_generation),
          new_token_generation: invitation.token_generation,
          original_expires_at: invitation.expires_at.iso8601,
          root_actor_id: context.root_identity_id,
          step_up_assurance_reference:,
          superseded_email_delivery_id: delivery_id,
          reason: required_text(reason, 2_000)
        }
      )
      result
    end
    {
      invitation: serialize_owner_invitation(rotated.fetch(:invitation)),
      delivery_token: token
    }
  end

  def list_organizations(context:, brand_id: nil)
    { organizations: directory.list_organizations(brand_id:, limit: 300)
      .map { |organization| serialize_organization(organization) } }
  end

  def create_organization(context:, brand_id:, name:)
    organization = transaction_boundary.call do
      record = directory.create_organization(brand_id:, name:)
      append_event!(context:, action: "platform.organization.created", target_type: "organization",
        target_id: record.id, metadata: { brand_id: record.brand_id })
      record
    end
    { organization: serialize_organization(organization) }
  end

  def transition_organization(context:, id:, status:)
    organization = transaction_boundary.call do
      record = directory.transition_organization(id:, status:)
      append_event!(context:, action: "platform.organization.status_changed",
        target_type: "organization", target_id: record.id,
        metadata: { brand_id: record.brand_id, status: record.status })
      record
    end
    { organization: serialize_organization(organization) }
  end

  def list_branches(context:, brand_id: nil, organization_id: nil)
    { branches: directory.list_branches(brand_id:, organization_id:, limit: 500)
      .map { |branch| serialize_branch(branch) } }
  end

  def create_branch(context:, brand_id:, organization_id:, name:, timezone_name:)
    branch = transaction_boundary.call do
      record = directory.create_branch(brand_id:, organization_id:, name:, timezone_name:)
      append_event!(context:, action: "platform.branch.created", target_type: "branch",
        target_id: record.id, metadata: { brand_id:, organization_id: record.organization_id })
      record
    end
    { branch: serialize_branch(branch) }
  end

  def transition_branch(context:, id:, status:)
    branch = transaction_boundary.call do
      record = directory.transition_branch(id:, status:)
      append_event!(context:, action: "platform.branch.status_changed", target_type: "branch",
        target_id: record.id,
        metadata: { brand_id: record.brand_id, organization_id: record.organization_id,
                    status: record.status })
      record
    end
    { branch: serialize_branch(branch) }
  end

  def list_accounts(context:, status: nil)
    owner_ids = identity_gateway.owner_memberships(limit: 10_000)
      .map { |membership| membership.owner_identity.id }.uniq
    owners = owner_ids.filter_map do |owner_id|
      owner = identity_gateway.owner_identity(id: owner_id)
      owner if !status.present? || owner&.status == status
    end.first(300)
    workforce = identity_gateway.workforce_users(
      organization_ids: directory.all_organization_ids,
      status: status.presence,
      limit: 500
    )
    {
      owner_identities: owners.map { |owner| serialize_owner_identity(owner) },
      workforce_identities: workforce.map { |user| serialize_workforce_identity(user) }
    }
  end

  def security_center(context:)
    root = target_directory.root_identity(id: context.root_identity_id)
    {
      root: {
        id: root.id,
        account_identifier: root.account_identifier,
        display_name: root.display_name,
        status: root.status,
        activated_at: root.activated_at,
        security_version: root.security_version,
        authentication_policy_version: root.authentication_policy_version,
        totp_confirmed_at: root.totp_confirmed_at
      },
      recovery_credentials: root.recovery_credentials.order(:purpose).map do |credential|
        {
          purpose: credential.purpose,
          status: credential.status,
          last_used_at: credential.last_used_at,
          revoked_at: credential.revoked_at,
          created_at: credential.created_at
        }
      end,
      sessions: root.authentication_sessions.order(authenticated_at: :desc).map do |session|
        serialize_root_session(session, current_session_id: context.session_id)
      end
    }
  end

  def revoke_root_session(context:, id:, reason: "revoked_by_platform_root")
    session = transaction_boundary.call do
      record = identity_gateway.revoke_root_session(
        root_identity_id: context.root_identity_id,
        session_id: id,
        reason: required_text(reason, 160),
        now: Time.current
      ) || raise(Error::NotFound)
      append_event!(context:, action: "platform.root.session.revoked",
        target_type: "platform_root_session", target_id: record.id)
      record
    end
    { session: serialize_root_session(session, current_session_id: context.session_id) }
  end

  def list_audit_events(context:, action: nil, actor_type: nil, outcome: nil, limit: 100)
    events = audit_trail.list(
      action: action.presence,
      actor_type: actor_type.presence,
      outcome: outcome.presence,
      limit: [ [ Integer(limit), 1 ].max, 500 ].min
    )
    { events: serialize_events(events) }
  end

  def list_support_grants(context:, brand_id: nil, status: nil)
    expire_support_grants!
    { grants: support_access.list(brand_id:, status:, limit: 200)
      .map { |grant| serialize_support_grant(grant) } }
  end

  def request_support_access(context:, brand_id:, business_justification:, scope: {}, duration_minutes: 60)
    grant = transaction_boundary.call do
      brand = find_brand(brand_id, lock: true)
      duration = Integer(duration_minutes)
      raise Error::InvalidInput unless duration.between?(15, 240)
      start_time = Time.current
      record = support_access.create(attributes: {
        brand_id: brand.id,
        requested_by_root_id: context.root_identity_id,
        status: "requested",
        business_justification: required_text(business_justification, 2_000),
        scope: scope.is_a?(Hash) ? scope : raise(Error::InvalidInput),
        read_only: true,
        starts_at: start_time,
        expires_at: start_time + duration.minutes
      })
      event = append_event!(context:, action: "platform.support.access_requested",
        target_type: "platform_support_access_grant", target_id: record.id,
        outcome: "requested", metadata: { brand_id: brand.id, expires_at: record.expires_at.iso8601 })
      notify_active_brand_owners!(
        brand_id: brand.id,
        event:,
        title: I18n.t("notifications.success.support_requested_title"),
        body: I18n.t("notifications.success.support_requested_body", expires_at: record.expires_at.utc.iso8601),
        severity: "critical"
      )
      record
    end
    { grant: serialize_support_grant(grant) }
  end

  def activate_support_access(context:, id:)
    grant = transaction_boundary.call do
      record = support_access.activate(id:, now: Time.current) || raise(Error::NotFound)
      event = append_event!(context:, action: "platform.support.access_activated",
        target_type: "platform_support_access_grant", target_id: record.id,
        outcome: "approved", metadata: { brand_id: record.brand_id, expires_at: record.expires_at.iso8601 })
      notify_active_brand_owners!(
        brand_id: record.brand_id,
        event:,
        title: I18n.t("notifications.success.support_activated_title"),
        body: I18n.t("notifications.success.support_activated_body", expires_at: record.expires_at.utc.iso8601),
        severity: "critical"
      )
      record
    end
    { grant: serialize_support_grant(grant) }
  end

  def revoke_support_access(context:, id:, reason:)
    grant = transaction_boundary.call do
      record = support_access.revoke(
        id:,
        reason: required_text(reason, 160),
        now: Time.current
      ) || raise(Error::Conflict)
      event = append_event!(context:, action: "platform.support.access_revoked",
        target_type: "platform_support_access_grant", target_id: record.id,
        outcome: "revoked", metadata: { brand_id: record.brand_id })
      notify_active_brand_owners!(
        brand_id: record.brand_id,
        event:,
        title: I18n.t("notifications.success.support_revoked_title"),
        body: I18n.t("notifications.success.support_revoked_by_root_body"),
        severity: "critical"
      )
      record
    end
    { grant: serialize_support_grant(grant) }
  end

  def settings(context:)
    policy = current_policy
    {
      governance_policy: {
        version: policy.version,
        status: policy.status,
        addition_rule: policy.addition_rule,
        removal_rule: policy.removal_rule,
        root_countersign_removal: policy.root_countersign_removal,
        protect_final_active_owner: policy.protect_final_active_owner,
        rules: policy.rules,
        effective_from: policy.effective_from
      },
      authentication: {
        session_idle_seconds: Rails.configuration.x.platform_auth.session_idle_seconds,
        session_absolute_seconds: Rails.configuration.x.platform_auth.session_absolute_seconds,
        step_up_seconds: Rails.configuration.x.platform_auth.step_up_seconds,
        policy_version:
          ROOT_AUTHENTICATION_POLICY_VERSION,
        normal_login_factors: %w[account_identifier pin totp],
        recovery_credential_count: 2
      }
    }
  end

  def operations(context:)
    notification_snapshot = notification_health.call
    {
      database_time: transaction_boundary.database_time,
      process_role: ENV.fetch("AFTER_FOUR_PROCESS_ROLE", "combined"),
      pending_owner_invitations: identity_gateway.pending_owner_invitation_count,
      expired_support_grants_reconciled: expire_support_grants!,
      notifications: {
        delivery_enabled: PlatformNotificationsComposition.delivery_enabled?,
        status_counts: notification_snapshot.status_counts,
        overdue_delivery_count: notification_snapshot.overdue_delivery_count,
        stale_lease_count: notification_snapshot.stale_lease_count,
        orphaned_provider_event_count: notification_snapshot.orphaned_provider_event_count,
        active_suppression_count: notification_snapshot.active_suppression_count,
        oldest_due_at: notification_snapshot.oldest_due_at,
        observed_at: notification_snapshot.observed_at
      }
    }
  end

  private

  attr_reader :notification_publisher, :notification_health, :notification_store, :governance_lifecycle,
    :directory, :identity_gateway, :invitation_reconciliation, :governance_repository, :support_access,
    :audit_trail, :target_directory, :transaction_boundary

  def notify_governance_participants!(proposal:, event:, title:, body:)
    membership_ids = proposal.eligible_membership_ids.dup
    membership_ids << proposal.target_membership_id if proposal.target_membership_id
    identity_gateway.owner_recipients_for_memberships(
      membership_ids: membership_ids.compact.uniq,
      target_owner_identity_id: proposal.target_owner_identity_id
    ).map do |owner|
      notification_publisher.owner_administration_event(
        owner:,
        source_event_key: "platform-event:#{event.id}",
        event_type: event.action,
        title:,
        body:,
        event_reference: proposal.id,
        occurred_at: event.occurred_at,
        severity: "critical"
      ).notification_id
    end
  end

  def append_proposal_notification_ids!(proposal, ids)
    governance_repository.append_notification_ids(
      proposal_id: proposal.id,
      notification_ids: ids
    )
  end

  def notify_active_brand_owners!(brand_id:, event:, title:, body:, severity: "important")
    identity_gateway.active_owner_recipients(brand_id:).each do |owner|
      notification_publisher.owner_administration_event(
        owner:,
        source_event_key: "platform-event:#{event.id}",
        event_type: event.action,
        title:,
        body:,
        event_reference: event.target_id,
        occurred_at: event.occurred_at,
        severity:,
        action_path: "/owner/administration/support"
      )
    end
  end

  def find_brand(id, lock: false)
    directory.find_brand(id:, lock:)
  end

  def current_policy
    governance_repository.current_policy(
      version: Identity::Domain::Policies::EqualOwnerGovernancePolicy::VERSION,
      status: "approved"
    ) || raise(Error::Conflict)
  end

  def expire_support_grants!
    support_access.expire(now: Time.current)
  end

  def append_event!(context:, action:, target_type:, target_id:, outcome: "succeeded", metadata: {})
    audit_trail.append(attributes: {
      actor_type: "platform_root",
      actor_id: context.root_identity_id,
      session_id: context.session_id,
      action:,
      target_type:,
      target_id:,
      outcome:,
      correlation_id: SecureRandom.uuid,
      policy_version: POLICY_VERSION,
      metadata:,
      occurred_at: Time.current,
      recorded_at: Time.current
    })
  end

  def required_text(value, maximum)
    text = value.to_s.strip
    raise Error::InvalidInput if text.empty? || text.length > maximum

    text
  end

  def required_email(value)
    email = required_text(value, 254).downcase
    raise Error::InvalidInput unless URI::MailTo::EMAIL_REGEXP.match?(email)

    email
  end

  def required_owner_code(value)
    code = required_text(value, 100)
    raise Error::InvalidInput unless code.match?(/\A[A-Za-z0-9][A-Za-z0-9._-]{2,99}\z/)

    code
  end

  def required_password(password, confirmation)
    normalized = password.to_s.unicode_normalize(:nfc)
    raise Error::InvalidInput unless normalized == confirmation.to_s.unicode_normalize(:nfc)
    raise Error::InvalidInput unless normalized.length.between?(12, 128)

    normalized
  end

  def normalized_slug(value)
    slug = required_text(value, 100).downcase
    raise Error::InvalidInput unless slug.match?(/\A[a-z0-9](?:[a-z0-9-]{0,98}[a-z0-9])?\z/)

    slug
  end

  def digest(value)
    Digest::SHA256.hexdigest(value.to_s)
  end

  def serialize_brand(brand)
    brand.to_h
  end

  def serialize_organization(organization)
    organization.to_h
  end

  def serialize_branch(branch)
    branch.to_h
  end

  def owners_for(brand_id)
    identity_gateway.owner_memberships(brand_id:, limit: 10_000).reverse.map do |membership|
      serialize_owner_membership(membership)
    end
  end

  def serialize_owner_membership(membership)
    {
      id: membership.id, brand_id: membership.brand_id,
      owner_identity: serialize_owner_identity(membership.owner_identity),
      status: membership.status, generation: membership.generation,
      effective_from: membership.effective_from, ended_at: membership.ended_at,
      governance_policy_version: membership.governance_policy_version,
      invitation: membership.invitation && serialize_owner_invitation(membership.invitation),
      created_at: membership.created_at
    }
  end

  def serialize_owner_identity(owner)
    owner_code = owner.owner_code if owner.respond_to?(:owner_code)
    {
      id: owner.id, owner_id: owner_code || owner.id, email: owner.email,
      display_name: owner.display_name, status: owner.status,
      activated_at: owner.activated_at, suspended_at: owner.suspended_at, revoked_at: owner.revoked_at
    }
  end

  def serialize_owner_assignment(assignment)
    {
      id: assignment.id,
      owner_identity_id: assignment.owner_identity_id,
      brand_id: assignment.brand_id,
      status: assignment.status,
      assigned_at: assignment.assigned_at,
      suspended_at: assignment.suspended_at,
      ended_at: assignment.ended_at
    }
  end

  def serialize_owner_invitation(invitation)
    {
      id: invitation.id, brand_id: invitation.brand_id,
      owner_identity_id: invitation.owner_identity_id, email: invitation.email,
      status: invitation.status, token_generation: invitation.token_generation,
      expires_at: invitation.expires_at, created_at: invitation.created_at,
      reissue_eligible: invitation.status == "pending" && invitation.expires_at > Time.current
    }
  end

  def serialize_owner_proposal(proposal)
    {
      id: proposal.id, brand_id: proposal.brand_id,
      target_owner_identity_id: proposal.target_owner_identity_id,
      target_membership_id: proposal.target_membership_id,
      action: proposal.action, policy_version: proposal.policy_version,
      status: proposal.status, reason: proposal.reason,
      eligible_membership_ids: proposal.eligible_membership_ids,
      approval_threshold: proposal.approval_threshold,
      decision_rule: proposal.decision_rule,
      proposed_by_type: proposal.proposed_by_type,
      proposed_by_id: proposal.proposed_by_id,
      root_countersign_required: proposal.root_countersign_required,
      notice_ends_at: proposal.notice_ends_at,
      execution_due_at: proposal.execution_due_at,
      review_expires_at: proposal.review_expires_at,
      expires_at: proposal.expires_at, resolved_at: proposal.resolved_at,
      executed_at: proposal.executed_at,
      correlation_id: proposal.correlation_id,
      revalidation_result: proposal.revalidation_result,
      notification_ids: proposal.notification_ids,
      decisions: governance_repository.decisions(proposal_id: proposal.id).map do |record|
        { decider_type: record.decider_type, decider_id: record.decider_id,
          decider_membership_id: record.decider_membership_id,
          decision: record.decision, reason: record.reason,
          authentication_session_id: record.authentication_session_id,
          assurance_level: record.assurance_level,
          decided_at: record.decided_at }
      end
    }
  end

  def serialize_workforce_identity(user)
    {
      id: user.id, organization_id: user.organization_id, username: user.username,
      email: user.email, status: user.status,
      roles: user.roles.map do |role|
        { id: role.id, role_code: role.role_code, brand_id: role.brand_id,
          branch_id: role.branch_id, effective_from: role.effective_from,
          effective_until: role.effective_until }
      end
    }
  end

  def serialize_root_session(session, current_session_id:)
    {
      id: session.id, current: session.id == current_session_id,
      authentication_method: session.authentication_method,
      client_label: session.client_label, authenticated_at: session.authenticated_at,
      last_seen_at: session.last_seen_at, idle_expires_at: session.idle_expires_at,
      absolute_expires_at: session.absolute_expires_at, revoked_at: session.revoked_at,
      revocation_reason: session.revocation_reason
    }
  end

  def serialize_events(scope)
    scope.map do |event|
      {
        id: event.id, actor_type: event.actor_type, actor_id: event.actor_id,
        session_id: event.session_id, action: event.action, target_type: event.target_type,
        target_id: event.target_id, outcome: event.outcome, correlation_id: event.correlation_id,
        policy_version: event.policy_version, metadata: event.metadata,
        occurred_at: event.occurred_at, recorded_at: event.recorded_at
      }
    end
  end

  def serialize_support_grant(grant)
    {
      id: grant.id, brand_id: grant.brand_id, status: grant.status,
      business_justification: grant.business_justification, scope: grant.scope,
      read_only: grant.read_only, starts_at: grant.starts_at, expires_at: grant.expires_at,
      approved_by_membership_id: grant.approved_by_membership_id,
      approved_at: grant.approved_at, activated_at: grant.activated_at,
      revoked_at: grant.revoked_at, revocation_reason: grant.revocation_reason,
      created_at: grant.created_at
    }
  end
end
