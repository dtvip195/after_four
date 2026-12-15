class OwnerBranchOnboardingRegistrar <
  BrandManagement::Application::Ports::BranchOnboardingRegistrar
  def initialize(service: BranchOnboardingService.new)
    @service = service
  end

  def register(branch:, owner_identity_id:)
    service.create(
      branch:,
      actor_type: "brand_owner",
      actor_id: owner_identity_id
    )
  end

  private

  attr_reader :service
end
