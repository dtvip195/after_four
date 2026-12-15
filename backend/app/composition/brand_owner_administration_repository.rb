require "digest"
require "securerandom"
require "uri"

class BrandOwnerAdministrationRepository
  include Identity::Application::Ports::OwnerAdministrationRepository

  POLICY_VERSION = "owner-administration-v1"
  TargetOwnerAuthority = Data.define(:id)

  def initialize(audit_log:, bank_beneficiary_administration:,
    governance_policy: Identity::Domain::Policies::EqualOwnerGovernancePolicy.new,
    notification_publisher: PlatformNotificationPublisher.new,
    governance_lifecycle: nil,
    directory: OrganizationPlatformDirectoryComposition.use_case,
    identity_gateway: IdentityAdministrationComposition.gateway,
    invitation_reconciliation: OwnerInvitationReconciliation.new,
    governance_repository: IdentityAdministrationComposition.governance_repository,
    workforce_identity: IdentityAdministrationComposition.workforce_gateway,
    workforce_access: WorkforceAdministrationComposition.gateway,
    branch_onboarding: BranchOnboardingService.new,
    growth_reporting: ReportingComposition.growth_overview,
    notification_health: PlatformNotificationsComposition.delivery_health,
    support_access: PlatformAdministrationPersistenceComposition.support_access,
    transaction_boundary: PlatformAdministrationPersistenceComposition.transaction_boundary)
    @audit_log = audit_log
    @governance_policy = governance_policy
    @notification_publisher = notification_publisher
    @governance_lifecycle = governance_lifecycle || OwnerGovernanceLifecycle.new(
      policy: governance_policy,
      notification_publisher:
    )
    @directory = directory
    @identity_gateway = identity_gateway
    @invitation_reconciliation = invitation_reconciliation
    @governance_repository = governance_repository
    @workforce_identity = workforce_identity
    @workforce_access = workforce_access
    @branch_onboarding = branch_onboarding
    @growth_reporting = growth_reporting
    @notification_health = notification_health
    @bank_beneficiary_administration = bank_beneficiary_administration
    @support_access = support_access
    @transaction_boundary = transaction_boundary
  end

  def call(operation:, context:, input:)
    public_send(operation, context:, **input)
  rescue Platform::Administration::Application::Ports::TransactionBoundary::NotFound
    raise Identity::Application::OwnerAdministrationErrors::NotFound
  rescue KeyError
    raise Identity::Application::OwnerAdministrationErrors::NotFound
  rescue Platform::Administration::Application::Ports::TransactionBoundary::Conflict
    raise Identity::Application::OwnerAdministrationErrors::Conflict
  rescue Platform::Administration::Application::Ports::TransactionBoundary::InvalidInput
    raise Identity::Application::OwnerAdministrationErrors::InvalidInput
  rescue Platform::Notifications::Application::Errors::DeliveryUnavailable
    raise Identity::Application::OwnerAdministrationErrors::DependencyUnavailable
  rescue Payments::Application::Ports::BeneficiaryConfigurationAdministration::InvalidConfiguration
    raise Identity::Application::OwnerAdministrationErrors::DependencyUnavailable
  rescue Payments::Application::Ports::BeneficiaryConfigurationAdministration::NotFound
    raise Identity::Application::OwnerAdministrationErrors::NotFound
  end

  def dashboard(context:)
    memberships = active_memberships(context)
    brand_ids = memberships.map(&:brand_id)
    directory_counts = directory.counts_for_brands(brand_ids:)
    identity_counts = identity_gateway.platform_counts(
      organization_ids: directory_counts.fetch(:organization_ids)
    )
    {
      owner: serialize_owner(identity_gateway.owner_identity(id: context.owner_identity_id)),
      memberships: memberships.map { |membership| serialize_membership(membership) },
      owner_memberships: brand_ids.flat_map do |brand_id|
        identity_gateway.owner_memberships(brand_id:, limit: 10_000).reverse
      end
        .map { |membership| serialize_owner_membership(membership) },
      credentials: identity_gateway.owner_credentials(owner_identity_id: context.owner_identity_id)
        .map { |credential| serialize_owner_credential(credential) },
      counts: {
        brands: brand_ids.length,
        organizations: directory_counts.fetch(:organizations),
        branches: directory_counts.fetch(:branches),
        workforce_accounts: identity_counts.fetch(:workforce_accounts),
        pending_governance_proposals: brand_ids.sum do |brand_id|
          governance_repository.list_proposals(brand_id:, limit: 10_000)
            .count { |proposal| OwnerGovernanceLifecycle::ACTIVE_STATUSES.include?(proposal.status) }
        end,
        support_requests: brand_ids.sum do |brand_id|
          support_access.list(brand_id:, status: "requested", limit: 10_000).length
        end
      }
    }
  end

  def list_organizations(context:, brand_id:)
    membership_for!(context, brand_id)
    { organizations: directory.list_organizations(brand_id:)
      .map { |record| serialize_organization(record) } }
  end

  def create_organization(context:, brand_id:, name:)
    membership = membership_for!(context, brand_id)
    organization = transaction_boundary.call do
      record = directory.create_organization(brand_id:, name:)
      append_event!(context:, membership:, action: "owner.organization.created",
        target_type: "organization", target_id: record.id, metadata: { brand_id: })
      record
    end
    { organization: serialize_organization(organization) }
  end

  def list_branches(context:, brand_id:, organization_id: nil)
    membership_for!(context, brand_id)
    { branches: directory.list_branches(brand_id:, organization_id:)
      .map { |record| serialize_branch(record) } }
  end

  def create_branch(context:, brand_id:, organization_id:, name:, timezone_name:)
    membership = membership_for!(context, brand_id)
    branch, onboarding = transaction_boundary.call do
      record = directory.create_branch(
        brand_id:, organization_id:, name:, timezone_name:, status: "suspended"
      )
      profile = branch_onboarding.create(
        branch: record, actor_type: "brand_owner", actor_id: context.owner_identity_id
      )
      append_event!(context:, membership:, action: "owner.branch.created",
        target_type: "branch", target_id: record.id,
        metadata: { brand_id:, organization_id: record.organization_id,
                    onboarding_status: profile.fetch(:onboarding_status) })
      [ record, profile ]
    end
    { branch: serialize_branch(branch), onboarding: onboarding }
  end

  def list_branch_onboarding(context:)
    brand_id = target_brand_id!(context)
    { onboarding: branch_onboarding.list(brand_id:) }
  end

  def integration_status(context:)
    target_brand_id!(context)
    configuration = Platform::NotificationEmailConfiguration.new
    snapshot = notification_health.call
    configuration_valid = begin
      configuration.validate!
    rescue ArgumentError
      false
    end
    email_process_role = configuration.process_role
    api_key_observable = %w[combined delivery].include?(email_process_role)
    webhook_secret_observable = %w[combined webhook].include?(email_process_role)
    integration_status = if !configuration.enabled?
      "disabled"
    elsif configuration_valid
      "configuration_enabled_worker_unverified"
    else
      "configuration_required"
    end
    {
      integrations: [
        {
          code: "resend_email",
          provider: configuration.provider,
          status: integration_status,
          named_provider: true,
          configuration: {
            delivery_enabled: configuration.enabled?,
            process_role: email_process_role,
            api_key_present: api_key_observable ? ENV["RESEND_API_KEY"].to_s.present? : nil,
            api_key_observation: api_key_observable ? "current_process" : "not_observable",
            webhook_signing_secret_present: webhook_secret_observable ?
              ENV["RESEND_WEBHOOK_SIGNING_SECRET"].to_s.present? : nil,
            webhook_secret_observation: webhook_secret_observable ?
              "current_process" : "not_observable",
            delivery_worker_readiness: "requires_independent_worker_health_evidence",
            sender_address_present: ENV["PLATFORM_EMAIL_FROM"].to_s.present?,
            provider_domain_verification: "verify_in_resend_control_plane",
            runtime_configuration_valid: configuration_valid
          },
          operations: {
            status_counts: snapshot.status_counts,
            overdue_delivery_count: snapshot.overdue_delivery_count,
            stale_lease_count: snapshot.stale_lease_count,
            orphaned_provider_event_count: snapshot.orphaned_provider_event_count,
            active_suppression_count: snapshot.active_suppression_count,
            oldest_due_at: snapshot.oldest_due_at,
            observed_at: snapshot.observed_at
          }
        },
        gated_integration("customer_marketing_sms", "A named provider and Vietnamese marketing/privacy review are required."),
        gated_integration("electronic_invoice", "A named provider and qualified Vietnamese tax/legal review are required."),
        gated_integration("accounting_export", "A named accounting target and approved data contract are required.")
      ]
    }
  end

  def growth_overview(context:)
    brand_id = target_brand_id!(context)
    branches = directory.list_branches(brand_id:)
    organization_ids = directory.organization_ids(brand_id:)
    overview = growth_reporting.call(
      branch_ids: branches.map(&:id), organization_ids: organization_ids
    )
    rows = branches.map do |branch|
      { branch: serialize_branch(branch) }.merge(overview.fetch(:branches).fetch(branch.id))
    end
    { branches: rows, totals: overview.fetch(:totals) }
  end

  def configure_branch(context:, brand_id:, id:, settings:, expected_version:)
    membership = target_owner_authority!(context, brand_id)
    profile = transaction_boundary.call do
      result = branch_onboarding.configure(
        branch_id: id, brand_id:, actor_type: "brand_owner",
        actor_id: context.owner_identity_id, settings:, expected_version:
      )
      append_event!(context:, membership:, action: "owner.branch.onboarding_configured",
        target_type: "branch", target_id: id,
        metadata: { brand_id:, onboarding_status: result.fetch(:onboarding_status),
                    prerequisites: result.fetch(:prerequisites) })
      result
    end
    { onboarding: profile }
  end

  def activate_branch(context:, brand_id:, id:, expected_version:)
    membership = target_owner_authority!(context, brand_id)
    profile = transaction_boundary.call do
      result = branch_onboarding.activate(
        branch_id: id, brand_id:, actor_type: "brand_owner",
        actor_id: context.owner_identity_id, expected_version:
      )
      append_event!(context:, membership:, action: "owner.branch.activated",
        target_type: "branch", target_id: id,
        metadata: { brand_id:, prerequisites: result.fetch(:prerequisites) })
      result
    end
    { onboarding: profile }
  end

  def suspend_branch(context:, brand_id:, id:, expected_version:)
    membership = target_owner_authority!(context, brand_id)
    profile = transaction_boundary.call do
      result = branch_onboarding.suspend(
        branch_id: id, brand_id:, actor_type: "brand_owner",
        actor_id: context.owner_identity_id, expected_version:
      )
      append_event!(context:, membership:, action: "owner.branch.suspended",
        target_type: "branch", target_id: id, outcome: "revoked",
        metadata: { brand_id: })
      result
    end
    { onboarding: profile }
  end

  def list_workforce(context:, brand_id:, organization_id: nil)
    membership_for!(context, brand_id)
    expire_workforce_invitations!
    expire_workforce_delegations!
    organization_ids = directory.organization_ids(brand_id:)
    if organization_id.present?
      organization_ids &= [ organization_id ]
    end
    {
      identities: workforce_identity.users(organization_ids:, limit: 500)
        .map { |user| serialize_user(user) },
      invitations: workforce_access.invitations(brand_id:, limit: 200)
        .map { |invitation| serialize_workforce_invitation(invitation) },
      delegations: workforce_access.delegations(brand_id:, limit: 200)
        .map { |delegation| serialize_workforce_delegation(delegation) }
    }
  end

  def invite_workforce(context:, brand_id:, organization_id:, branch_id:, role_code:, email:, username:)
    membership = membership_for!(context, brand_id)
    token = SecureRandom.urlsafe_base64(32)
    invitation = transaction_boundary.call do
      raise ArgumentError unless %w[branch_manager staff].include?(role_code)
      active_branch = directory.branch_in_scope?(
        brand_id:, organization_id:, branch_id:, active_only: true, lock: true
      )
      onboarding_manager = role_code == "branch_manager" &&
        authorized_manager_onboarding_branch?(
          brand_id:, organization_id:, branch_id:, lock: true
        )
      unless active_branch || onboarding_manager
        raise KeyError, "Branch is not active or in authorized Manager onboarding"
      end
      record = workforce_access.create_invitation(attributes: {
        brand_id:, organization_id:, branch_id:,
        invited_by_membership_id: membership.id,
        role_code:, email: required_email(email), username: required_text(username, 100),
        token_digest: digest(token), status: "pending", expires_at: 72.hours.from_now
      })
      event = append_event!(context:, membership:, action: "owner.workforce.invitation_created",
        target_type: "workforce_access_invitation", target_id: record.id,
        metadata: { brand_id:, organization_id:, branch_id:, role_code: })
      notification_publisher.workforce_invitation(
        invitation: record,
        token:,
        source_event_key: "platform-event:#{event.id}"
      )
      record
    end
    { invitation: serialize_workforce_invitation(invitation), delivery_token: token }
  end

  def invite_owner_workforce(context:, brand_id:, organization_id:, branch_id:, username:)
    membership = membership_for!(context, brand_id)
    owner = identity_gateway.owner_identity(id: context.owner_identity_id) ||
      raise(KeyError, "Owner identity not found")
    email = required_email(owner.email)
    token = SecureRandom.urlsafe_base64(32)
    invitation = transaction_boundary.call do
      unless directory.branch_in_scope?(
        brand_id:, organization_id:, branch_id:, active_only: false, lock: true
      )
        raise KeyError, "Branch is not in the Brand and Organization"
      end
      if workforce_identity.user_by_email(organization_id:, email:)
        raise Identity::Application::OwnerAdministrationErrors::Conflict
      end
      pending_owner_invitation = workforce_access.invitations(brand_id:, limit: 10_000).any? do |candidate|
        candidate.role_code == "owner" && candidate.status == "pending" &&
          candidate.email.casecmp?(email)
      end
      if pending_owner_invitation
        raise Identity::Application::OwnerAdministrationErrors::Conflict
      end
      record = workforce_access.create_invitation(attributes: {
        brand_id: brand_id,
        organization_id: organization_id,
        branch_id: branch_id,
        invited_by_membership_id: membership.id,
        role_code: "owner",
        email: email,
        username: required_text(username, 100),
        token_digest: digest(token),
        status: "pending",
        expires_at: 72.hours.from_now
      })
      event = append_event!(
        context: context,
        membership: membership,
        action: "owner.business_access.invitation_created",
        target_type: "workforce_access_invitation",
        target_id: record.id,
        metadata: { brand_id: brand_id, organization_id: organization_id, branch_id: branch_id,
                    role_code: "owner", owner_identity_id: owner.id }
      )
      notification_publisher.workforce_invitation(
        invitation: record,
        token: token,
        source_event_key: "platform-event:#{event.id}"
      )
      record
    end
    { invitation: serialize_workforce_invitation(invitation), delivery_token: token }
  end

  def list_bank_beneficiary_configurations(context:, brand_id:)
    membership_for!(context, brand_id)
    {
      configurations: bank_beneficiary_administration.list(brand_id: brand_id)
        .map { |configuration| serialize_bank_beneficiary_configuration(configuration) }
    }
  end

  def configure_bank_beneficiary(context:, brand_id:, organization_id:, branch_id:,
    bank_name:, account_holder:, account_number:, qr_payload: nil)
    membership = membership_for!(context, brand_id)
    configuration = transaction_boundary.call do
      unless directory.branch_in_scope?(
        brand_id:, organization_id:, branch_id:, active_only: false, lock: true
      )
        raise KeyError, "Branch is not in the Brand and Organization"
      end
      record = bank_beneficiary_administration.configure(
        brand_id: brand_id,
        organization_id: organization_id,
        branch_id: branch_id,
        owner_membership_id: membership.id,
        bank_name: bank_name,
        account_holder: account_holder,
        account_number: account_number,
        qr_payload: qr_payload
      )
      append_event!(
        context: context,
        membership: membership,
        action: "owner.bank_beneficiary.configuration_activated",
        target_type: "bank_transfer_beneficiary_configuration",
        target_id: record.id,
        metadata: {
          brand_id: brand_id,
          organization_id: organization_id,
          branch_id: branch_id,
          version: record.version,
          configuration_digest: record.configuration_digest,
          masked_account_number: record.masked_account_number,
          qr_payload_digest: record.qr_payload_digest
        }.compact
      )
      record
    end
    { configuration: serialize_bank_beneficiary_configuration(configuration) }
  end

  def revoke_bank_beneficiary_configuration(context:, brand_id:, id:, reason:)
    membership = membership_for!(context, brand_id)
    required_text(reason, 160)
    configuration = transaction_boundary.call do
      record = bank_beneficiary_administration.revoke(
        id: id,
        brand_id: brand_id,
        owner_membership_id: membership.id
      )
      append_event!(
        context: context,
        membership: membership,
        action: "owner.bank_beneficiary.configuration_revoked",
        target_type: "bank_transfer_beneficiary_configuration",
        target_id: record.id,
        outcome: "revoked",
        metadata: { brand_id: brand_id, branch_id: record.branch_id,
                    version: record.version, reason: required_text(reason, 160) }
      )
      record
    end
    { configuration: serialize_bank_beneficiary_configuration(configuration) }
  end

  def transition_workforce(context:, brand_id:, user_id:, status:, reason:)
    membership = membership_for!(context, brand_id)
    raise ArgumentError unless %w[suspended deactivated].include?(status)
    user = transaction_boundary.call do
      organization_ids = directory.organization_ids(brand_id:)
      now = Time.current
      required_text(reason, 160)
      transition = workforce_identity.transition_access(
        user_id:,
        organization_ids:,
        status:,
        owner_membership_id: membership.id,
        now:
      ) || raise(KeyError, "active workforce User not found")
      workforce_access.terminate_assignments(
        organization_id: transition.user.organization_id,
        employee_ids: transition.employee_ids,
        approval_reference: transition.approval_reference,
        actor_reference: membership.id,
        now:
      )
      record = transition.user
      event = append_event!(context:, membership:, action: "owner.workforce.account_#{status}",
        target_type: "workforce_user", target_id: record.id, outcome: "revoked",
        metadata: { brand_id:, organization_id: record.organization_id,
                    reason: required_text(reason, 160) })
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
        id:,
        brand_id:,
        now: Time.current
      ) || raise(KeyError, "pending workforce invitation not found")
      append_event!(context:, membership:, action: "owner.workforce.invitation_cancelled",
        target_type: "workforce_access_invitation", target_id: record.id, outcome: "revoked",
        metadata: { brand_id:, reason: required_text(reason, 160) })
      record
    end
    { invitation: serialize_workforce_invitation(invitation) }
  end

  def create_workforce_delegation(context:, brand_id:, organization_id:, branch_id:,
    manager_user_id:, duration_hours: 720)
    membership = membership_for!(context, brand_id)
    delegation = transaction_boundary.call do
      unless directory.branch_in_scope?(brand_id:, organization_id:, branch_id:, lock: true)
        raise KeyError, "Branch is not active in the Brand and Organization"
      end
      now = Time.current
      unless workforce_identity.active_manager?(
        user_id: manager_user_id,
        organization_id:,
        brand_id:,
        branch_id:,
        now:
      )
        raise ArgumentError, "Manager lacks an effective Branch Manager role"
      end

      record = workforce_access.create_delegation(attributes: {
        brand_id:, organization_id:, branch_id:, manager_user_id:,
        granted_by_membership_id: membership.id,
        status: "active",
        expires_at: now + [ [ Integer(duration_hours), 1 ].max, 2_160 ].min.hours
      })
      append_event!(context:, membership:, action: "owner.workforce.delegation_created",
        target_type: "workforce_invitation_delegation", target_id: record.id,
        metadata: { brand_id:, organization_id:, branch_id:, manager_user_id: })
      record
    end
    { delegation: serialize_workforce_delegation(delegation) }
  end

  def revoke_workforce_delegation(context:, brand_id:, id:, reason:)
    membership = membership_for!(context, brand_id)
    delegation = transaction_boundary.call do
      record = workforce_access.revoke_delegation(
        id:,
        brand_id:,
        reason: required_text(reason, 160),
        now: Time.current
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
      organization_ids = directory.organization_ids(brand_id:)
      result = workforce_identity.issue_recovery(
        user_id:,
        organization_ids:,
        brand_id:,
        owner_identity_id: context.owner_identity_id,
        owner_session_id: context.session_id,
        assurance_reference: owner_assurance_reference,
        command_intent_digest: owner_assurance_intent_digest,
        now: Time.current
      ) || raise(KeyError, "active workforce User not found")
      record = result.user
      event = append_event!(context:, membership:, action: "owner.workforce.recovery_issued",
        target_type: "workforce_user", target_id: record.id, outcome: "approved",
        metadata: { brand_id:, organization_id: record.organization_id,
                    reason: required_text(reason, 160) })
      notification_publisher.workforce_recovery(
        user: record,
        token: result.delivery_token,
        source_event_key: "platform-event:#{event.id}"
      )
      result
    end
    { user: serialize_user(recovery.user), delivery_token: recovery.delivery_token }
  end

  def list_governance_proposals(context:, brand_id:)
    membership_for!(context, brand_id)
    governance_lifecycle.reconcile_due!
    proposals = governance_repository.list_proposals(brand_id:, limit: 200)
    { proposals: proposals.map { |proposal| serialize_proposal(proposal) } }
  end

  def create_governance_proposal(context:, brand_id:, action:, reason:, target_email: nil,
    target_display_name: nil, target_membership_id: nil)
    membership = membership_for!(context, brand_id)
    if action == "add"
      target_owner = identity_gateway.owner_identity_by_email(email: required_email(target_email))
      if target_owner
        invitation_reconciliation.reconcile_due!(
          brand_id:,
          owner_identity_id: target_owner.id
        )
      end
    end
    token = nil
    final_owner_denied = false
    proposal = transaction_boundary.call do
      policy = current_policy
      now = Time.current
      target_owner, target_membership = governance_target(
        brand_id:, action:, target_email:, target_display_name:, target_membership_id:
      )
      if action == "depart"
        unless target_owner.id == context.owner_identity_id && target_membership&.id == membership.id
          raise ArgumentError, "an Owner may depart only their own membership"
        end
      elsif target_owner.id == context.owner_identity_id
        raise ArgumentError, "an Owner cannot decide their own membership change"
      end

      active_membership_ids = identity_gateway.owner_memberships(
        brand_id:,
        statuses: "active",
        limit: 10_000
      ).map(&:id).sort
      suspension_root_countersigned = target_membership && root_countersigned_suspension?(target_membership)
      plan = governance_policy.plan(
        action:,
        active_membership_ids:,
        target_membership_id: target_membership&.id,
        suspension_root_countersigned:
      )
      if %w[depart suspend emergency_suspend remove].include?(action) &&
          target_membership&.status == "active" && active_membership_ids.length <= 1
        append_event!(context:, membership:, action: "owner.governance.proposal_denied",
          target_type: "brand_owner_membership", target_id: target_membership.id,
          outcome: "denied", metadata: {
            brand_id:, action:, policy_version: policy.version,
            reason_code: "final_owner_continuity_required"
          })
        final_owner_denied = true
        next
      end

      record = governance_repository.create_proposal(attributes: {
        brand_id:, target_owner_identity_id: target_owner.id,
        target_membership_id: target_membership&.id,
        action:, status: "pending", governance_policy_id: policy.id,
        policy_version: policy.version,
        eligible_membership_ids: plan.eligible_membership_ids,
        approval_threshold: plan.approval_threshold,
        decision_rule: plan.decision_rule,
        proposed_by_type: "brand_owner", proposed_by_id: context.owner_identity_id,
        reason: required_text(reason, 2_000),
        root_countersign_required: plan.root_countersign_required,
        notice_ends_at: plan.notice_period.positive? ? now + plan.notice_period : nil,
        correlation_id: SecureRandom.uuid,
        expires_at: now + plan.proposal_lifetime
      })
      if plan.eligible_membership_ids.include?(membership.id)
        governance_repository.create_decision(attributes: {
          proposal_id: record.id, decider_type: "brand_owner",
          decider_id: context.owner_identity_id, decider_membership_id: membership.id,
          decision: "approve", reason: "Proposal submitted and approved by proposer",
          authentication_session_id: context.session_id,
          assurance_level: "owner_session",
          decided_at: now
        })
      end
      token = governance_lifecycle.resolve!(record, now:).delivery_token
      record = governance_repository.proposal(id: record.id)
      event = append_event!(context:, membership:, action: "owner.governance.proposal_created",
        target_type: "owner_membership_proposal", target_id: record.id,
        metadata: { brand_id:, action:, policy_version: policy.version,
                    approval_threshold: plan.approval_threshold })
      notification_ids = notify_governance_event!(
        proposal: record,
        event:,
        title: I18n.t("notifications.success.governance_proposal_created_title"),
        body: I18n.t("notifications.success.governance_proposal_created_body", action: record.action)
      )
      append_proposal_notification_ids!(record, notification_ids)
      record
    end
    if final_owner_denied
      raise Identity::Application::OwnerAdministrationErrors::FinalOwnerContinuityRequired,
        "a Brand must retain another active Owner"
    end

    payload = { proposal: serialize_proposal(governance_repository.proposal(id: proposal.id)) }
    payload[:delivery_token] = token if token
    payload
  end

  def decide_governance_proposal(context:, brand_id:, proposal_id:, decision:, reason:)
    membership = membership_for!(context, brand_id)
    token = nil
    admission_denied = false
    proposal = transaction_boundary.call do
      record = governance_repository.proposal(id: proposal_id, lock: true)
      unless record&.brand_id == brand_id && %w[pending awaiting_root under_review].include?(record.status)
        raise KeyError, "Owner governance proposal not found"
      end
      now = Time.current
      deadline = record.status == "under_review" ? record.review_expires_at : record.expires_at
      if deadline.nil? || deadline <= now || record.expires_at <= now
        governance_lifecycle.resolve!(record, now:)
        admission_denied = true
        next
      end
      raise ArgumentError unless record.eligible_membership_ids.include?(membership.id)
      raise ArgumentError unless %w[approve reject].include?(decision)

      governance_repository.create_decision(attributes: {
        proposal_id: record.id, decider_type: "brand_owner",
        decider_id: context.owner_identity_id, decider_membership_id: membership.id,
        decision:, reason: required_text(reason, 2_000),
        authentication_session_id: context.session_id,
        assurance_level: "owner_session",
        decided_at: now
      })
      token = governance_lifecycle.resolve!(record, now:).delivery_token
      record = governance_repository.proposal(id: record.id)
      event = append_event!(context:, membership:, action: "owner.governance.decision_recorded",
        target_type: "owner_membership_proposal", target_id: record.id,
        metadata: { brand_id:, decision: })
      notification_ids = notify_governance_event!(
        proposal: record,
        event:,
        title: I18n.t("notifications.success.governance_decision_recorded_title"),
        body: I18n.t("notifications.success.governance_decision_recorded_body", decision:, status: record.status)
      )
      append_proposal_notification_ids!(record, notification_ids)
      record
    end
    raise KeyError, "Owner governance proposal not found" if admission_denied

    payload = { proposal: serialize_proposal(governance_repository.proposal(id: proposal.id)) }
    payload[:delivery_token] = token if token
    payload
  end

  def cancel_governance_proposal(context:, brand_id:, proposal_id:, reason:)
    membership = membership_for!(context, brand_id)
    admission_denied = false
    proposal = transaction_boundary.call do
      record = governance_repository.proposal(id: proposal_id, lock: true)
      unless record&.brand_id == brand_id && %w[pending awaiting_root scheduled].include?(record.status)
        raise KeyError, "Owner governance proposal not found"
      end
      raise KeyError, "Owner governance proposal not found" unless record.action == "depart"
      now = Time.current
      if record.expires_at <= now
        governance_lifecycle.resolve!(record, now:)
        admission_denied = true
        next
      end
      raise ArgumentError unless record.proposed_by_type == "brand_owner" &&
        record.proposed_by_id == context.owner_identity_id

      decisions = governance_repository.decisions(proposal_id: record.id)
      other_owner_decision = decisions.any? do |decision_record|
        decision_record.decider_type == "brand_owner" &&
          decision_record.decider_membership_id != membership.id
      end
      root_decision = decisions.any? { |decision_record| decision_record.decider_type == "platform_root" }
      raise Identity::Application::OwnerAdministrationErrors::Conflict if other_owner_decision || root_decision

      record = governance_repository.update_proposal(
        id: record.id,
        attributes: {
        status: "cancelled",
        resolved_at: now,
        cancellation_reason: required_text(reason, 2_000),
        revalidation_result: { "result" => "cancelled_by_proposer",
                               "checked_at" => now.utc.iso8601(6) }
        }
      )
      event = append_event!(context:, membership:, action: "owner.governance.proposal_cancelled",
        target_type: "owner_membership_proposal", target_id: record.id,
        outcome: "revoked", metadata: { brand_id:, action: record.action })
      notification_ids = notify_governance_event!(
        proposal: record,
        event:,
        title: I18n.t("notifications.success.governance_proposal_cancelled_title"),
        body: I18n.t("notifications.success.governance_proposal_cancelled_body")
      )
      append_proposal_notification_ids!(record, notification_ids)
      record
    end
    raise KeyError, "Owner governance proposal not found" if admission_denied

    { proposal: serialize_proposal(governance_repository.proposal(id: proposal.id)) }
  end

  def list_support_access(context:, brand_id:)
    membership_for!(context, brand_id)
    expire_grants!
    { grants: support_access.list(brand_id:, limit: 200).map { |grant| serialize_grant(grant) } }
  end

  def approve_support_access(context:, brand_id:, id:)
    membership = membership_for!(context, brand_id)
    grant = transaction_boundary.call do
      record = support_access.approve(
        id:,
        brand_id:,
        membership_id: membership.id,
        now: Time.current
      ) || raise(KeyError, "active support request not found")
      event = append_event!(context:, membership:, action: "owner.support.access_approved",
        target_type: "platform_support_access_grant", target_id: record.id,
        outcome: "approved", metadata: { brand_id: })
      notify_support_event!(
        brand_id:,
        event:,
        title: I18n.t("notifications.success.support_approved_title"),
        body: I18n.t("notifications.success.support_approved_body", expires_at: record.expires_at.utc.iso8601),
        severity: "critical"
      )
      record
    end
    { grant: serialize_grant(grant) }
  end

  def revoke_support_access(context:, brand_id:, id:, reason:)
    membership = membership_for!(context, brand_id)
    grant = transaction_boundary.call do
      record = support_access.revoke(
        id:,
        brand_id:,
        reason: required_text(reason, 160),
        now: Time.current
      ) || raise(Identity::Application::OwnerAdministrationErrors::Conflict)
      event = append_event!(context:, membership:, action: "owner.support.access_revoked",
        target_type: "platform_support_access_grant", target_id: record.id,
        outcome: "revoked", metadata: { brand_id: })
      notify_support_event!(
        brand_id:,
        event:,
        title: I18n.t("notifications.success.support_revoked_title"),
        body: I18n.t("notifications.success.support_revoked_by_owner_body"),
        severity: "critical"
      )
      record
    end
    { grant: serialize_grant(grant) }
  end

  private

  attr_reader :audit_log, :governance_policy, :notification_publisher, :governance_lifecycle,
    :directory, :identity_gateway, :invitation_reconciliation, :governance_repository, :workforce_identity,
    :workforce_access, :branch_onboarding, :growth_reporting, :notification_health,
    :bank_beneficiary_administration, :support_access, :transaction_boundary

  def authorized_manager_onboarding_branch?(brand_id:, organization_id:, branch_id:, lock:)
    directory.branch_in_scope?(
      brand_id:, organization_id:, branch_id:, active_only: false, lock:
    ) && branch_onboarding.manager_assignment_allowed?(
      branch_id:, brand_id:, organization_id:
    )
  end

  def gated_integration(code, reason)
    {
      code:, provider: nil, status: "gated", named_provider: false,
      reason:, operations: nil
    }
  end

  def notify_support_event!(brand_id:, event:, title:, body:, severity:)
    notification_publisher.root_administration_event(
      source_event_key: "platform-event:#{event.id}",
      event_type: event.action,
      title:,
      body:,
      event_reference: event.target_id,
      occurred_at: event.occurred_at,
      severity:
    )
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

  def active_memberships(context)
    identity_gateway.owner_memberships(
      owner_identity_id: context.owner_identity_id,
      statuses: "active",
      limit: 10_000
    ).sort_by(&:brand_id)
  end

  def membership_for!(context, brand_id)
    identity_gateway.owner_memberships(
      brand_id:,
      owner_identity_id: context.owner_identity_id,
      statuses: "active",
      limit: 1
    ).first || raise(KeyError, "active Owner membership not found")
  end

  def target_brand_id!(context)
    brand_id = context.brand_id
    assignment_id = context.owner_brand_assignment_id
    raise KeyError, "active Owner Brand assignment not found" if
      brand_id.blank? || assignment_id.blank?

    brand_id
  end

  def target_owner_authority!(context, requested_brand_id)
    brand_id = target_brand_id!(context)
    raise KeyError, "Owner Brand context mismatch" unless requested_brand_id == brand_id

    TargetOwnerAuthority.new(id: context.owner_brand_assignment_id)
  end

  def current_policy
    governance_repository.current_policy(
      version: Identity::Domain::Policies::EqualOwnerGovernancePolicy::VERSION,
      status: "approved"
    ) || raise(KeyError, "approved Owner governance policy not found")
  end

  def governance_target(brand_id:, action:, target_email:, target_display_name:, target_membership_id:)
    raise ArgumentError unless %w[add suspend emergency_suspend remove depart restore].include?(action)
    if action == "add"
      email = required_email(target_email)
      owner = identity_gateway.owner_identity_by_email(email:)
      unless owner
        owner = identity_gateway.create_owner_identity(
          email:,
          display_name: required_text(target_display_name, 120),
          status: "invited"
        )
      end
      if governance_repository.membership_exists?(
        brand_id:,
        owner_identity_id: owner.id,
        statuses: %w[invited active suspended]
      )
        raise Identity::Application::OwnerAdministrationErrors::Conflict
      end
      [ owner, nil ]
    else
      statuses = case action
      when "restore" then %w[suspended]
      when "remove" then %w[active suspended]
      else %w[active]
      end
      membership = governance_repository.membership(
        id: target_membership_id,
        brand_id:,
        statuses:
      ) || raise(KeyError, "target Owner membership not found")
      owner = identity_gateway.owner_identity(id: membership.owner_identity_id) ||
        raise(KeyError, "target Owner identity not found")
      [ owner, membership ]
    end
  end

  def notify_governance_event!(proposal:, event:, title:, body:)
    membership_ids = proposal.eligible_membership_ids.dup
    membership_ids << proposal.target_membership_id if proposal.target_membership_id
    notification_ids = identity_gateway.owner_recipients_for_memberships(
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
        severity: proposal.action == "remove" ? "critical" : "important"
      ).notification_id
    end
    return notification_ids unless proposal.root_countersign_required

    published = notification_publisher.root_administration_event(
      source_event_key: "platform-event:#{event.id}",
      event_type: event.action,
      title: I18n.t("notifications.success.governance_root_countersign_required_title"),
      body: I18n.t("notifications.success.governance_root_countersign_required_body"),
      event_reference: proposal.id,
      occurred_at: event.occurred_at,
      severity: "critical",
      action_path: "/platform/administration/owners"
    )
    notification_ids << published.notification_id
    notification_ids
  end

  def append_proposal_notification_ids!(proposal, ids)
    governance_repository.append_notification_ids(
      proposal_id: proposal.id,
      notification_ids: ids
    )
  end

  def root_countersigned_suspension?(membership)
    proposal_id = membership.suspension_proposal_id
    return false unless proposal_id

    governance_repository.decisions(proposal_id:).any? do |decision|
      decision.decider_type == "platform_root" && decision.decision == "approve"
    end
  end

  def append_event!(context:, membership:, action:, target_type:, target_id:,
    outcome: "succeeded", metadata: {})
    audit_log.append!(
      actor_type: "brand_owner", actor_id: context.owner_identity_id,
      session_id: context.session_id, action:, target_type:, target_id:, outcome:,
      correlation_id: SecureRandom.uuid, policy_version: POLICY_VERSION,
      metadata: metadata.merge(owner_authority_metadata(membership)),
      occurred_at: Time.current, recorded_at: Time.current
    )
  end

  def owner_authority_metadata(authority)
    if authority.is_a?(TargetOwnerAuthority)
      { actor_owner_brand_assignment_id: authority.id }
    else
      { actor_membership_id: authority.id }
    end
  end

  def expire_grants!
    support_access.expire(now: Time.current)
  end

  def expire_workforce_invitations!
    workforce_access.expire_invitations(now: Time.current)
  end

  def expire_workforce_delegations!
    workforce_access.expire_delegations(now: Time.current)
  end

  def required_text(value, maximum)
    result = value.to_s.strip
    raise ArgumentError if result.empty? || result.length > maximum
    result
  end

  def required_email(value)
    email = required_text(value, 254).downcase
    raise ArgumentError unless URI::MailTo::EMAIL_REGEXP.match?(email)
    email
  end

  def digest(value)
    Digest::SHA256.hexdigest(value.to_s)
  end

  def serialize_owner(owner)
    { id: owner.id, email: owner.email, display_name: owner.display_name, status: owner.status }
  end

  def serialize_membership(membership)
    brand = directory.find_brand(id: membership.brand_id)
    { id: membership.id, brand: { id: brand.id, name: brand.name, slug: brand.slug,
      status: brand.status }, status: membership.status,
      governance_policy_version: membership.governance_policy_version,
      effective_from: membership.effective_from }
  end

  def serialize_owner_membership(membership)
    owner = membership.owner_identity
    { id: membership.id, brand_id: membership.brand_id,
      owner_identity_id: owner.id, display_name: owner.display_name, email: owner.email,
      owner_status: owner.status, status: membership.status,
      effective_from: membership.effective_from, ended_at: membership.ended_at }
  end

  def serialize_owner_credential(credential)
    { id: credential.id, nickname: credential.nickname,
      authenticator_attachment: credential.authenticator_attachment,
      backup_eligible: credential.backup_eligible, backed_up: credential.backed_up,
      last_used_at: credential.last_used_at, revoked_at: credential.revoked_at }
  end

  def serialize_organization(record)
    record.to_h.slice(:id, :brand_id, :name, :status, :branch_count)
  end

  def serialize_branch(record)
    record.to_h.slice(:id, :brand_id, :organization_id, :name, :timezone_name, :status)
  end

  def serialize_user(user)
    { id: user.id, organization_id: user.organization_id, username: user.username,
      email: user.email, status: user.status,
      roles: user.roles.map { |role| { role_code: role.role_code,
        brand_id: role.brand_id, branch_id: role.branch_id,
        effective_from: role.effective_from, effective_until: role.effective_until } } }
  end

  def serialize_workforce_invitation(invitation)
    { id: invitation.id, brand_id: invitation.brand_id,
      organization_id: invitation.organization_id, branch_id: invitation.branch_id,
      role_code: invitation.role_code, email: invitation.email, username: invitation.username,
      status: invitation.status, expires_at: invitation.expires_at, accepted_at: invitation.accepted_at,
      issued_by_user_id: invitation.issued_by_user_id,
      invitation_delegation_id: invitation.invitation_delegation_id }
  end

  def serialize_workforce_delegation(delegation)
    { id: delegation.id, brand_id: delegation.brand_id,
      organization_id: delegation.organization_id, branch_id: delegation.branch_id,
      manager_user_id: delegation.manager_user_id, status: delegation.status,
      granted_by_membership_id: delegation.granted_by_membership_id,
      expires_at: delegation.expires_at, revoked_at: delegation.revoked_at }
  end

  def serialize_bank_beneficiary_configuration(configuration)
    configuration.to_h
  end

  def serialize_proposal(proposal)
    decisions = governance_repository.decisions(proposal_id: proposal.id)
    { id: proposal.id, brand_id: proposal.brand_id,
      target_owner_identity_id: proposal.target_owner_identity_id,
      target_membership_id: proposal.target_membership_id, action: proposal.action,
      policy_version: proposal.policy_version,
      status: proposal.status, eligible_membership_ids: proposal.eligible_membership_ids,
      approval_threshold: proposal.approval_threshold,
      decision_rule: proposal.decision_rule,
      proposed_by_type: proposal.proposed_by_type,
      proposed_by_id: proposal.proposed_by_id,
      root_countersign_required: proposal.root_countersign_required,
      reason: proposal.reason, notice_ends_at: proposal.notice_ends_at,
      execution_due_at: proposal.execution_due_at,
      review_expires_at: proposal.review_expires_at,
      expires_at: proposal.expires_at, resolved_at: proposal.resolved_at,
      executed_at: proposal.executed_at,
      correlation_id: proposal.correlation_id,
      revalidation_result: proposal.revalidation_result,
      notification_ids: proposal.notification_ids,
      decisions: decisions.map { |decision| { decider_type: decision.decider_type,
        decider_id: decision.decider_id, decider_membership_id: decision.decider_membership_id,
        decision: decision.decision, reason: decision.reason,
        authentication_session_id: decision.authentication_session_id,
        assurance_level: decision.assurance_level,
        decided_at: decision.decided_at } } }
  end

  def serialize_grant(grant)
    { id: grant.id, brand_id: grant.brand_id, status: grant.status,
      business_justification: grant.business_justification, scope: grant.scope,
      read_only: grant.read_only, starts_at: grant.starts_at, expires_at: grant.expires_at,
      approved_by_membership_id: grant.approved_by_membership_id,
      approved_at: grant.approved_at, activated_at: grant.activated_at,
      revoked_at: grant.revoked_at }
  end
end
