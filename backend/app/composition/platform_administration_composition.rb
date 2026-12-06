module PlatformAdministrationComposition
  module_function

  def console
    Platform::Administration::Application::Console.new(
      repository: PlatformAdministrationRepository.new,
      root_authorization: PlatformRootAuthorization.new
    )
  end
end
