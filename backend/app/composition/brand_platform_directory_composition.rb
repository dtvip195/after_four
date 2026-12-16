module BrandPlatformDirectoryComposition
  module_function

  def use_case
    BrandManagement::Application::UseCases::AdministerPlatformDirectory.new(
      repository: BrandManagement::Infrastructure::Persistence::ActiveRecordPlatformDirectoryRepository.new
    )
  end
end
