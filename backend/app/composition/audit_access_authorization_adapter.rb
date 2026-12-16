class AuditAccessAuthorizationAdapter
  CAPABILITIES = {
    read: Identity::Domain::ValueObjects::BrandCapability::AUDIT_BRAND_READ,
    export: Identity::Domain::ValueObjects::BrandCapability::AUDIT_BRAND_EXPORT,
    integrity_manifest: Identity::Domain::ValueObjects::BrandCapability::AUDIT_BRAND_INTEGRITY
  }.freeze

  def call(identity_authorization:, operation:)
    capability = CAPABILITIES.fetch(operation)
    unless Identity::Application::Contracts::BrandAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise Platform::AuditEvidence::Application::Errors::AccessDenied
    end

    Platform::AuditEvidence::Application::Contracts::AccessAuthorization.__send__(
      :issue,
      operation: operation,
      brand_reference: Platform::AuditEvidence::Domain::BrandReference.new(
        identity_authorization.brand_id
      ),
      actor_user_id: identity_authorization.user_id,
      actor_session_id: identity_authorization.session_id,
      authorization_reference: identity_authorization.correlation_reference.to_s,
      assurance_reference: identity_authorization.assurance_reference.to_s,
      authorized_at: identity_authorization.evaluated_at
    )
  rescue KeyError
    raise Platform::AuditEvidence::Application::Errors::AccessDenied
  end
end
