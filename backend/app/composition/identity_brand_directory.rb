class IdentityBrandDirectory
  include Identity::Application::Ports::BrandDirectory

  Reference = Identity::Application::Contracts::IdentityBrandReference
  AuthenticationReference = Identity::Application::Contracts::IdentityBrandAuthenticationReference

  def initialize(directory: BrandPlatformDirectoryComposition.use_case)
    @directory = directory
  end

  def resolve_active(identifier:, lock: false)
    brand = directory.find_brand_by_identifier(identifier:, active_only: true, lock:)
    brand && Reference.new(brand.id)
  end

  def resolve(identifier:, lock: false)
    brand = directory.find_brand_by_identifier(identifier:, active_only: false, lock:)
    brand && AuthenticationReference.new(brand.id, status: brand.status)
  end

  private

  attr_reader :directory
end
