module OrganizationPlatformDirectoryComposition
  module_function

  def use_case
    Organization::Application::UseCases::AdministerPlatformDirectory.new(
      repository: Organization::Infrastructure::Persistence::ActiveRecordPlatformDirectoryRepository.new
    )
  end
end
