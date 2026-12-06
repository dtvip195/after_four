class PlatformRootAuthorization
  include Platform::Administration::Application::Ports::RootAuthorization

  def trusted?(context)
    Identity::Application::Contracts::TrustedPlatformContext.trusted?(context)
  end

  def step_up_satisfied?(context:, action_code:, target_id: nil)
    PlatformRootIdentityComposition.authentication_use_case.call(
      operation: :assurance_valid,
      context:,
      action_code:,
      target_id:
    ).success?
  end
end
