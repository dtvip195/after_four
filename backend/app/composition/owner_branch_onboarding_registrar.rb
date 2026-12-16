class OwnerBranchOnboardingRegistrar <
  BrandManagement::Application::Ports::BranchOnboardingRegistrar
  def initialize(service: BranchOnboardingComposition.use_case)
    @service = service
  end

  def register(branch_id:, brand_id:, owner_identity_id:)
    service.create(
      branch_id:,
      brand_id:,
      actor_type: "brand_owner",
      actor_id: owner_identity_id
    )
  end

  private

  attr_reader :service
end
