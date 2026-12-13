class BusinessAuthenticationBranchEligibilityAdapter
  include Identity::Application::Ports::BusinessAuthenticationBranchEligibility

  def initialize(directory: OrganizationPlatformDirectoryComposition.use_case)
    @directory = directory
  end

  def active?(branch_id:, organization_id:)
    directory.active_branch_in_organization?(
      branch_id: branch_id,
      organization_id: organization_id
    )
  rescue ArgumentError, ActiveRecord::ActiveRecordError
    false
  end

  private

  attr_reader :directory
end
