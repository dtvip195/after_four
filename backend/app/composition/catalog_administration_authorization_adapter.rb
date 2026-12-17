class CatalogAdministrationAuthorizationAdapter
  Capability = Identity::Domain::ValueObjects::BrandCapability
  CAPABILITIES = Catalog::Application::OperationRegistry::ENTRIES.except(:availability_transition).transform_values do |entry|
    Capability.resolve(entry.capability)
  end.merge(catalog_read: Capability::CATALOG_READ).freeze

  def self.capability_for(operation) = CAPABILITIES.fetch(operation)

  def call(identity_authorization:, operation:)
    capability = self.class.capability_for(operation)
    workforce = Identity::Application::Contracts::BrandAuthorization.trusted?(identity_authorization)
    owner = Identity::Application::Contracts::BusinessAuthorization.trusted?(identity_authorization) &&
      identity_authorization.authority_kind == :brand_ownership
    unless (workforce || owner) && identity_authorization.capability.equal?(capability)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    Catalog::Application::Contracts::AdministrationAuthorization.__send__(
      :issue,
      operation: operation,
      brand_id: identity_authorization.brand_id,
      actor_id: identity_authorization.user_id,
      session_id: identity_authorization.session_id,
      correlation_id: identity_authorization.correlation_reference.to_s,
      assurance_reference: identity_authorization.assurance_reference.to_s,
      membership_reference: identity_authorization.membership_id,
      authority_kind: owner ? :brand_ownership : :permission_profile,
      authorized_at: identity_authorization.evaluated_at
    )
  rescue KeyError
    raise Catalog::Application::Errors::UnauthorizedAdministration
  end
end
