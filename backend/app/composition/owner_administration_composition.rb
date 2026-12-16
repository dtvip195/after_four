module OwnerAdministrationComposition
  module_function

  def use_case
    Identity::Application::UseCases::OwnerAdministration.new(
      governance: governance_administration,
      workflow: Identity::Application::Workflows::OwnerAdministrationWorkflow.new(
        audit_log: PlatformAdministrationAuditLog.new,
        bank_beneficiary_administration: PaymentComposition.beneficiary_configuration_administration,
        notification_publisher: PlatformNotificationPublisher.new,
        directory: BrandPlatformDirectoryComposition.use_case,
        identity_gateway: IdentityAdministrationComposition.gateway,
        workforce_identity: IdentityAdministrationComposition.workforce_gateway,
        workforce_access: WorkforceAdministrationComposition.gateway,
        branch_onboarding: BranchOnboardingComposition.use_case,
        growth_reporting: ReportingComposition.growth_overview,
        notification_health: PlatformNotificationsComposition.delivery_health,
        integration_configuration: OwnerIntegrationConfiguration.new,
        support_access: PlatformAdministrationPersistenceComposition.support_access,
        permission_settings: AccessControlComposition.permission_settings,
        transaction_boundary: PlatformAdministrationPersistenceComposition.transaction_boundary
      )
    )
  end

  def governance_administration
    repository = IdentityAdministrationComposition.governance_repository
    audit_log = PlatformAdministrationAuditLog.new
    lifecycle = OwnerGovernanceLifecycle.new(repository:, audit_log:)
    Identity::Application::UseCases::OwnerGovernanceAdministration.new(
      repository:,
      lifecycle:,
      audit_log:
    )
  end
end
