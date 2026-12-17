module PlatformAdministrationComposition
  module_function

  def console
    Platform::Administration::Application::Console.new(
      owner_governance: owner_governance,
      workflow: Platform::Administration::Application::Workflows::AdministrationWorkflow.new(
        notification_publisher: PlatformNotificationPublisher.new,
        notification_health: PlatformNotificationsComposition.delivery_health,
        directory: BrandPlatformDirectoryComposition.use_case,
        identity_gateway: IdentityAdministrationComposition.gateway,
        support_access: PlatformAdministrationPersistenceComposition.support_access,
        audit_trail: PlatformAdministrationPersistenceComposition.audit_trail,
        target_directory: PlatformAdministrationPersistenceComposition.target_directory,
        transaction_boundary: PlatformAdministrationPersistenceComposition.transaction_boundary,
        runtime_configuration: PlatformAdministrationRuntimeConfiguration.new,
        brand_role_provisioner: BrandRoleProvisioningAdapter.new
      ),
      root_authorization: PlatformRootAuthorization.new
    )
  end

  def owner_governance
    repository = IdentityAdministrationComposition.governance_repository
    audit_log = PlatformAdministrationAuditLog.new
    lifecycle = OwnerGovernanceLifecycle.new(repository:, audit_log:)
    Identity::Application::UseCases::RootOwnerGovernanceAdministration.new(
      repository:,
      lifecycle:,
      audit_log:,
      invitation_notifications: OwnerAdmissionInvitationNotificationRelay.new
    )
  end
end
