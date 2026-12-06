module IdentityAdministrationComposition
  module_function

  def gateway
    Identity::Infrastructure::Persistence::ActiveRecordPrivilegedIdentityAdministration.new
  end

  def governance_repository
    Identity::Infrastructure::Persistence::ActiveRecordOwnerGovernanceRepository.new
  end

  def workforce_gateway
    Identity::Infrastructure::Persistence::ActiveRecordWorkforceIdentityAdministration.new
  end
end
