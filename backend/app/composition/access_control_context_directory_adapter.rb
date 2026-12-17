class AccessControlContextDirectoryAdapter
  IDENTITY_DIRECTORY_PORT = Identity::Application::Ports::AccessControlDirectory
  BRAND_DIRECTORY_PORT = BrandManagement::Application::Ports::AccessControlDirectory

  include AccessControl::Application::Ports::IdentityAuthority
  include AccessControl::Application::Ports::BranchDirectory
  include AccessControl::Application::Ports::AdministrationDirectory
  include AccessControl::Application::Ports::BrandLock

  def initialize(
    identity_directory:
      Identity::Infrastructure::Persistence::ActiveRecordAccessControlDirectory.new,
    brand_directory:
      BrandManagement::Infrastructure::Persistence::ActiveRecordAccessControlDirectory.new
  )
    unless identity_directory.is_a?(IDENTITY_DIRECTORY_PORT)
      raise ArgumentError, "Identity directory port is required"
    end
    unless brand_directory.is_a?(BRAND_DIRECTORY_PORT)
      raise ArgumentError, "Brand directory port is required"
    end

    @identity_directory = identity_directory
    @brand_directory = brand_directory
  end

  def workforce_current?(**attributes)
    identity_directory.workforce_authority_current?(**attributes)
  end

  def owner_current?(**attributes)
    identity_directory.owner_authority_current?(**attributes)
  end

  def active_brand_for(**attributes) = identity_directory.active_brand_for(**attributes)
  def accounts(brand_id:) = identity_directory.accounts(brand_id:)
  def account(brand_id:, user_id:) = identity_directory.account(brand_id:, user_id:)
  def branches(brand_id:) = brand_directory.branches(brand_id:)
  def branch(brand_id:, branch_id:) = brand_directory.branch(brand_id:, branch_id:)

  def active_branch(brand_id:, branch_id:)
    branch(brand_id:, branch_id:)&.then { |candidate| candidate if candidate.fetch(:status) == "active" }
  end

  def active_branches(brand_id:)
    branches(brand_id:).select { |branch| branch.fetch(:status) == "active" }.freeze
  end

  def synchronize(brand_id:, &block)
    brand_directory.synchronize_brand(brand_id:, &block)
  end

  private

  attr_reader :identity_directory, :brand_directory
end
