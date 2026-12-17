module BranchOnboardingComposition
  module_function

  def use_case
    BrandManagement::Application::UseCases::ManageBranchOnboarding.new(
      repository:
        BrandManagement::Infrastructure::Persistence::ActiveRecordBranchOnboardingRepository.new,
      directory: BrandPlatformDirectoryComposition.use_case,
      manager_assignment_readiness:
        AccessControl::Infrastructure::Adapters::ActiveRecordManagerAssignmentReadiness.new(
          administration_directory: AccessControlComposition.context_directory
        ),
      catalog_readiness:
        Catalog::Infrastructure::Adapters::ActiveRecordBranchOnboardingReadiness.new
    )
  end
end
