module Identity::Application::Workflows::OwnerAdministrationWorkflow::BranchAndIntegrationOperations
  def list_branch_onboarding(context:)
    brand_id = target_brand_id!(context)
    { onboarding: branch_onboarding.list(brand_id:) }
  end

  def integration_status(context:)
    target_brand_id!(context)
    configuration = integration_configuration.email_status
    snapshot = notification_health.call
    integration_status = if !configuration.delivery_enabled
      "disabled"
    elsif configuration.runtime_configuration_valid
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
            delivery_enabled: configuration.delivery_enabled,
            process_role: configuration.process_role,
            api_key_present: configuration.api_key_present,
            api_key_observation: configuration.api_key_observation,
            webhook_signing_secret_present: configuration.webhook_signing_secret_present,
            webhook_secret_observation: configuration.webhook_secret_observation,
            delivery_worker_readiness: "requires_independent_worker_health_evidence",
            sender_address_present: configuration.sender_address_present,
            provider_domain_verification: configuration.provider_domain_verification,
            runtime_configuration_valid: configuration.runtime_configuration_valid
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
    overview = growth_reporting.call(
      branch_ids: branches.map(&:id), brand_ids: [ brand_id ]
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

  private

  def gated_integration(code, reason)
    {
      code:, provider: nil, status: "gated", named_provider: false,
      reason:, operations: nil
    }
  end

  def serialize_branch(record)
    record.to_h.slice(:id, :brand_id, :name, :timezone_name, :status)
  end
end
