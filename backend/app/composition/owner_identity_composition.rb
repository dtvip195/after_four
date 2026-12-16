module OwnerIdentityComposition
  module_function

  def authentication_use_case
    Identity::Application::UseCases::OwnerAuthentication.new(
      adapter: Identity::Infrastructure::Adapters::PasswordOwnerAuthentication.new(
        audit_log: PlatformAdministrationAuditLog.new,
        brand_directory: IdentityAdministrationComposition.brand_directory
      )
    )
  end
end
