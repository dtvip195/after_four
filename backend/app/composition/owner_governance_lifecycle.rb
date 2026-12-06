class OwnerGovernanceLifecycle < Identity::Application::UseCases::OwnerGovernanceLifecycle
  def initialize(policy: Identity::Domain::Policies::EqualOwnerGovernancePolicy.new,
    notification_publisher: PlatformNotificationPublisher.new,
    repository: IdentityAdministrationComposition.governance_repository,
    brand_directory: OrganizationPlatformDirectoryComposition.use_case,
    audit_log: PlatformAdministrationAuditLog.new,
    notifications: nil,
    clock: -> { Time.current })
    super(
      repository:,
      brand_directory:,
      audit_log:,
      notifications: notifications || OwnerGovernanceNotificationRelay.new(
        publisher: notification_publisher
      ),
      policy:,
      clock:
    )
  end
end
