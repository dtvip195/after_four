module CatalogContextDirectoryComposition
  module_function

  def read(identity_authorization:)
    unless Identity::Application::Contracts::BrandAuthorization.trusted?(identity_authorization) &&
        identity_authorization.capability.equal?(
          Identity::Domain::ValueObjects::BrandCapability::CATALOG_READ
        )
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    query.call(
      brand_reference: BrandManagement::Application::Contracts::BrandReference.new(
        identity_authorization.brand_id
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
      brand_reference: BrandManagement::Application::Contracts::BrandReference.new(
        context.brand_id
      )
    )
  rescue ArgumentError
    raise Catalog::Application::Errors::ResourceNotFound
  end

  def query
    BrandManagement::Application::Queries::ReadOperationalContextDirectory.new(
      reader: BrandManagement::Infrastructure::Persistence::ActiveRecordOperationalContextDirectoryReader.new
    )
  end
  private_class_method :query
end
