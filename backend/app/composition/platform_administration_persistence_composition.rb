module PlatformAdministrationPersistenceComposition
  module_function

  def transaction_boundary
    Platform::Administration::Infrastructure::ActiveRecordTransactionBoundary.new
  end

  def support_access
    Platform::Administration::Infrastructure::Persistence::ActiveRecordSupportAccessStore.new
  end

  def audit_trail
    Platform::Administration::Infrastructure::Persistence::ActiveRecordAuditTrail.new
  end

  def target_directory
    PlatformTargetAdministrationDirectory.new
  end

  def managed_device_governance_store
    Identity::Infrastructure::Adapters::ActiveRecordManagedDeviceGovernanceStore.new
  end
end
