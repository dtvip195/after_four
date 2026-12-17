module AccessControlComposition
  module_function

  def context_directory = AccessControlContextDirectoryAdapter.new

  def branch_permission_authority
    directory = context_directory
    AccessControl::Infrastructure::Adapters::ActiveRecordBranchPermissionAuthority.new(
      identity_authority: directory,
      branch_directory: directory
    )
  end

  def workforce_branch_membership_reader
    AccessControl::Infrastructure::Adapters::ActiveRecordWorkforceBranchMembershipReader.new(
      branch_directory: context_directory
    )
  end

  def permission_settings
    AccessControl::Application::UseCases::ManagePermissionSettings.new(
      repository: AccessControl::Infrastructure::Persistence::ActiveRecordPermissionSettingsRepository.new(
        audit_log: PlatformAdministrationAuditLog.new,
        branch_onboarding: BranchOnboardingComposition.use_case,
        administration_directory: context_directory
      )
    )
  end

  def business_authorization
    AccessControl::Application::UseCases::AuthorizeBranchOperation.new(
      authority: branch_permission_authority
    )
  end

  def effective_branch_access
    AccessControl::Application::UseCases::ReadEffectiveBranchAccess.new(
      authority: branch_permission_authority
    )
  end

  def default_role_provisioner
    AccessControl::Application::UseCases::ProvisionDefaultRoles.new(
      repository: AccessControl::Infrastructure::Persistence::ActiveRecordDefaultRoleRepository.new(
        brand_lock: context_directory
      )
    )
  end

  def owner_business_authorization
    AccessControl::Application::UseCases::AuthorizeOwnerBranchOperation.new(
      authority: AccessControl::Infrastructure::Adapters::ActiveRecordOwnerBranchAuthority.new(
        identity_authority: context_directory,
        branch_directory: context_directory
      )
    )
  end
end
