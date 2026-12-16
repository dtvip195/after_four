module OwnerInvitationComposition
  module_function

  def acceptance
    Identity::Application::UseCases::AcceptOwnerInvitation.new(
      repository: IdentityAdministrationComposition.governance_repository,
      audit_log: PlatformAdministrationAuditLog.new
    )
  end
end
