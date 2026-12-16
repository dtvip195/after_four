module OwnerIdentityComposition
  module_function

  def authentication_use_case
    Identity::Application::UseCases::OwnerAuthentication.new(
      adapter: Identity::Infrastructure::Adapters::PasswordOwnerAuthentication.new(
        audit_log: PlatformAdministrationAuditLog.new
      )
    )
  end
end
