class IdentityBrandDirectory
  include Identity::Application::Ports::BrandDirectory

  Reference = Identity::Application::Contracts::IdentityBrandReference

  def initialize(directory: BrandPlatformDirectoryComposition.use_case)
    @directory = directory
  end

  def resolve_active(identifier:, lock: false)
    brand = directory.find_brand_by_identifier(identifier:, active_only: true, lock:)
    brand && Reference.new(brand.id)
  end

  private

  attr_reader :directory
end
