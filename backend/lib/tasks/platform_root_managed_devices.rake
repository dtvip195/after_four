namespace :platform_root do
  namespace :devices do
    desc "Register a pending Platform Root managed-device identity through the application governance workflow"
    task register: :environment do
      result = platform_root_device_governance.register(
        context: platform_root_device_context,
        identity: ENV.fetch("PLATFORM_ROOT_DEVICE_IDENTITY"),
        label: ENV.fetch("PLATFORM_ROOT_DEVICE_LABEL"),
        platform: ENV.fetch("PLATFORM_ROOT_DEVICE_PLATFORM")
      )
      puts "Pending managed device registered: #{result.fetch(:id)}"
    end

    desc "Approve a pending Platform Root managed device with a distinct active Root approver"
    task approve: :environment do
      result = platform_root_device_governance.approve(
        context: platform_root_device_context(approver: true),
        id: ENV.fetch("PLATFORM_ROOT_MANAGED_DEVICE_ID"),
        reason: ENV.fetch("PLATFORM_ROOT_DEVICE_APPROVAL_REASON")
      )
      puts "Managed device approved: #{result.fetch(:id)}"
    end

    desc "Revoke a Platform Root managed device and its active sessions atomically"
    task revoke: :environment do
      result = platform_root_device_governance.revoke(
        context: platform_root_device_context,
        id: ENV.fetch("PLATFORM_ROOT_MANAGED_DEVICE_ID"),
        reason: ENV.fetch("PLATFORM_ROOT_DEVICE_REVOCATION_REASON")
      )
      puts "Managed device and its active Root sessions revoked: #{result.fetch(:id)}"
    end
  end
end

def platform_root_device_governance
  Platform::Administration::Application::Workflows::ManagedDeviceGovernance.new(
    store: PlatformAdministrationPersistenceComposition.managed_device_governance_store,
    audit_trail: PlatformAdministrationPersistenceComposition.audit_trail,
    transaction_boundary: PlatformAdministrationPersistenceComposition.transaction_boundary
  )
end

def platform_root_device_context(approver: false)
  key = approver ? "PLATFORM_ROOT_APPROVER_ID" : "PLATFORM_ROOT_ACTOR_ID"
  session_key = approver ? "PLATFORM_ROOT_APPROVAL_SESSION_ID" : "PLATFORM_ROOT_REGISTRATION_SESSION_ID"
  Struct.new(:root_identity_id, :session_id).new(ENV.fetch(key), ENV.fetch(session_key))
end
