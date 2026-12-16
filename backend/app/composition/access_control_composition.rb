module AccessControlComposition
  module_function

  def permission_settings
    AccessControl::Application::UseCases::ManagePermissionSettings.new(
      repository: AccessControl::Infrastructure::Persistence::ActiveRecordPermissionSettingsRepository.new(
        audit_log: PlatformAdministrationAuditLog.new,
        branch_onboarding: BranchOnboardingComposition.use_case
      )
    )
  end

  def business_authorization
    AccessControl::Application::UseCases::AuthorizeBranchOperation.new(
      authority: AccessControl::Infrastructure::Adapters::ActiveRecordBranchPermissionAuthority.new
    )
  end
end
