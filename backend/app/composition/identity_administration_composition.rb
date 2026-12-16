module IdentityAdministrationComposition
  module_function

  def gateway
    Identity::Infrastructure::Persistence::ActiveRecordPrivilegedIdentityAdministration.new(
      membership_administration:
    )
  end

  def workforce_gateway
    Identity::Infrastructure::Persistence::ActiveRecordWorkforceIdentityAdministration.new(
      membership_administration:
    )
  end

  def governance_repository
    Identity::Infrastructure::Persistence::ActiveRecordOwnerGovernanceRepository.new(
      brand_directory:
    )
  end

  def brand_directory = IdentityBrandDirectory.new

  def membership_administration
    AccessControl::Infrastructure::Adapters::ActiveRecordWorkforceMembershipAdministration.new
  end
end
