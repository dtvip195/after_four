class PlatformRootAuthorization
  include Platform::Administration::Application::Ports::RootAuthorization

  def trusted?(context)
    Identity::Application::Contracts::TrustedPlatformContext.trusted?(context)
  end

  def step_up_satisfied?(context:, action_code:, target_id: nil)
    step_up_reference(context:, action_code:, target_id:).present?
  end

  def step_up_reference(context:, action_code:, target_id: nil)
    result = PlatformRootIdentityComposition.authentication_use_case.call(
      operation: :assurance_valid,
      context:,
      action_code:,
      target_id:
    )
    result.success? ? result.payload[:assurance_reference] : nil
  end
end
