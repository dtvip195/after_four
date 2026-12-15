module OwnerDashboardComposition
  module_function

  def use_case
    BrandManagement::Application::UseCases::ReadOwnerDashboard.new(
      brand_directory:
        BrandManagement::Infrastructure::Persistence::ActiveRecordOwnerBrandDirectory.new(
          audit_log: PlatformAdministrationAuditLog.new,
          onboarding_registrar: OwnerBranchOnboardingRegistrar.new
        ),
      workforce_directory:
        Identity::Infrastructure::Persistence::ActiveRecordOwnerWorkforceAccounts.new(
          audit_log: PlatformAdministrationAuditLog.new
        ),
      permission_directory:
        AccessControl::Infrastructure::Persistence::ActiveRecordPermissionSettingsRepository.new(
          audit_log: PlatformAdministrationAuditLog.new
        )
    )
  end

  def call(context:)
    unless Identity::Application::Contracts::TrustedOwnerContext.trusted?(context) &&
      context.brand_id && context.owner_brand_assignment_id
      return BrandManagement::Application::Contracts::OwnerBrandManagementResult.failure(
        "authentication_required"
      )
    end

    scope = BrandManagement::Application::Contracts::TrustedOwnerScope.__send__(
      :issue,
      owner_identity_id: context.owner_identity_id,
      brand_id: context.brand_id
    )
    use_case.call(context: scope)
  rescue AccessControl::Application::Errors::RepositoryFailure
    BrandManagement::Application::Contracts::OwnerBrandManagementResult.failure(
      "dashboard_unavailable"
    )
  end
end
