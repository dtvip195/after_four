class CatalogAdministrationAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::OrganizationCapability
  CAPABILITIES = Catalog::Application::OperationRegistry::ENTRIES.except(:availability_transition).transform_values do |entry|
    Capability.resolve(entry.capability)
  end.merge(catalog_read: Capability::CATALOG_READ).freeze

  def self.capability_for(operation) = CAPABILITIES.fetch(operation)

  def call(identity_authorization:, operation:)
    capability = self.class.capability_for(operation)
    unless Identity::Application::Contracts::OrganizationAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(capability)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    Catalog::Application::Contracts::AdministrationAuthorization.__send__(
      :issue,
      operation: operation,
      organization_id: identity_authorization.organization_id,
      actor_id: identity_authorization.user_id,
      session_id: identity_authorization.session_id,
      correlation_id: identity_authorization.correlation_reference.to_s,
      assurance_reference: identity_authorization.assurance_reference.to_s,
      role_assignment_reference: identity_authorization.role_assignment_id,
      authorized_at: identity_authorization.evaluated_at
    )
  rescue KeyError
    raise Catalog::Application::Errors::UnauthorizedAdministration
  end
end
