module PlatformRootIdentityComposition
  module_function

  def authentication_use_case
    Identity::Application::UseCases::PlatformRootAuthentication.new(
      adapter: Identity::Infrastructure::Adapters::TransitionalPlatformRootAuthentication.new(
        target: Identity::Infrastructure::Adapters::PinTotpPlatformRootAuthentication.new(
          audit_log: PlatformAdministrationAuditLog.new
        ),
        legacy: Identity::Infrastructure::Adapters::WebauthnPlatformRootAuthentication.new(
          audit_log: PlatformAdministrationAuditLog.new,
          factor_policy: Rails.configuration.x.platform_auth.root_factor_policy,
          relying_party: Rails.configuration.x.platform_auth.webauthn_relying_party
        )
      )
    )
  end

  def managed_device_ingress
    Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress.new
  end
end
