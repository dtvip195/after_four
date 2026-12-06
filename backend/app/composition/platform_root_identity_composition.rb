module PlatformRootIdentityComposition
  module_function

  def authentication_use_case
    Identity::Application::UseCases::PlatformRootAuthentication.new(
      adapter: Identity::Infrastructure::Adapters::WebauthnPlatformRootAuthentication.new(
        audit_log: PlatformAdministrationAuditLog.new
      )
    )
  end
end
