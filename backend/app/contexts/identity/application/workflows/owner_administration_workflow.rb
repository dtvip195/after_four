require "digest"
require "securerandom"
require "uri"

class Identity::Application::Workflows::OwnerAdministrationWorkflow
  include BranchAndIntegrationOperations
  include WorkforceOperations

  POLICY_VERSION = "owner-administration-v1"
  TargetOwnerAuthority = Data.define(:id)

  def initialize(audit_log:, bank_beneficiary_administration:, notification_publisher:,
    directory:, identity_gateway:, workforce_identity:, workforce_access:, branch_onboarding:,
    growth_reporting:, notification_health:, support_access:, permission_settings:,
    integration_configuration:, transaction_boundary:)
    @audit_log = audit_log
    @notification_publisher = notification_publisher
    @directory = directory
    @identity_gateway = identity_gateway
    @workforce_identity = workforce_identity
    @workforce_access = workforce_access
    @branch_onboarding = branch_onboarding
    @growth_reporting = growth_reporting
    @notification_health = notification_health
    @integration_configuration = integration_configuration
    @bank_beneficiary_administration = bank_beneficiary_administration
    @support_access = support_access
    @permission_settings = permission_settings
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

  def list_bank_beneficiary_configurations(context:, brand_id:)
    membership_for!(context, brand_id)
    {
      configurations: bank_beneficiary_administration.list(brand_id: brand_id)
        .map { |configuration| serialize_bank_beneficiary_configuration(configuration) }
    }
  end

  def configure_bank_beneficiary(context:, brand_id:, branch_id:,
    bank_name:, account_holder:, account_number:, qr_payload: nil)
    membership = membership_for!(context, brand_id)
    configuration = transaction_boundary.call do
      unless directory.branch_in_scope?(
        brand_id:, branch_id:, active_only: false, lock: true
      )
        raise KeyError, "Branch is not in the Brand and Brand"
      end
      record = bank_beneficiary_administration.configure(
        brand_id: brand_id,
        branch_id: branch_id,
        owner_assignment_id: membership.id,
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
        owner_assignment_id: membership.id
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

  attr_reader :audit_log, :notification_publisher, :directory, :identity_gateway, :workforce_identity,
    :workforce_access, :branch_onboarding, :growth_reporting, :notification_health,
    :integration_configuration, :bank_beneficiary_administration, :support_access, :permission_settings,
    :transaction_boundary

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

  def target_brand_id!(context)
    brand_id = context.brand_id
    assignment_id = context.owner_brand_assignment_id
    raise KeyError, "active Owner Brand assignment not found" if
      brand_id.blank? || assignment_id.blank?

    brand_id
  end

  def membership_for!(context, requested_brand_id = nil)
    target_owner_authority!(context, requested_brand_id.presence || target_brand_id!(context))
  end

  def target_owner_authority!(context, requested_brand_id)
    brand_id = target_brand_id!(context)
    raise KeyError, "Owner Brand context mismatch" unless requested_brand_id == brand_id

    TargetOwnerAuthority.new(id: context.owner_brand_assignment_id)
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
    { actor_owner_brand_assignment_id: authority.id }
  end

  def expire_grants!
    support_access.expire(now: Time.current)
  end

  def required_text(value, maximum)
    result = value.to_s.strip
    raise ArgumentError if result.empty? || result.length > maximum
    result
  end

  def serialize_bank_beneficiary_configuration(configuration)
    configuration.to_h
  end

  def serialize_grant(grant)
    { id: grant.id, brand_id: grant.brand_id, status: grant.status,
      business_justification: grant.business_justification, scope: grant.scope,
      read_only: grant.read_only, starts_at: grant.starts_at, expires_at: grant.expires_at,
      approved_by_owner_brand_assignment_id: grant.approved_by_owner_brand_assignment_id,
      approved_at: grant.approved_at, activated_at: grant.activated_at,
      revoked_at: grant.revoked_at }
  end
end
