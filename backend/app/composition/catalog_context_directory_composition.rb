module CatalogContextDirectoryComposition
  module_function

  def read(identity_authorization:)
    unless Identity::Application::Contracts::OrganizationAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(
          Identity::Domain::ValueObjects::OrganizationCapability::CATALOG_READ
        )
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    query.call(
      organization_reference: Organization::Application::Contracts::OrganizationReference.new(
        identity_authorization.organization_id
      )
    )
  rescue ArgumentError
    raise Catalog::Application::Errors::ResourceNotFound
  end

  def read_for_trusted_context(context:)
    unless Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(context)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    query.call(
      organization_reference: Organization::Application::Contracts::OrganizationReference.new(
        context.organization_id
      )
    )
  rescue ArgumentError
    raise Catalog::Application::Errors::ResourceNotFound
  end

  def query
    Organization::Application::Queries::ReadOperationalContextDirectory.new(
      reader: Organization::Infrastructure::Persistence::ActiveRecordOperationalContextDirectoryReader.new
    )
  end
  private_class_method :query
end
