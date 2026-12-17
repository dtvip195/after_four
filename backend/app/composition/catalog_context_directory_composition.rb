module CatalogContextDirectoryComposition
  module_function

  def read(identity_authorization:, context:)
    workforce = Identity::Application::Contracts::BrandAuthorization.trusted?(identity_authorization)
    owner = Identity::Application::Contracts::BusinessAuthorization.trusted?(identity_authorization) &&
      identity_authorization.authority_kind == :brand_ownership
    unless (workforce || owner) && identity_authorization.capability.equal?(
      Identity::Domain::ValueObjects::BrandCapability::CATALOG_READ
    )
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end
    unless matching_context?(identity_authorization:, context:, workforce:, owner:)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    result = query.call(
      brand_reference: BrandManagement::Application::Contracts::BrandReference.new(
        identity_authorization.brand_id
      )
    )
    return result unless result.found? && workforce

    filter_for_workforce(result:, context:)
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

  def matching_context?(identity_authorization:, context:, workforce:, owner:)
    if workforce
      Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(context) &&
        context.user_id == identity_authorization.user_id &&
        context.session_id == identity_authorization.session_id &&
        context.brand_id == identity_authorization.brand_id
    elsif owner
      Identity::Application::Contracts::TrustedOwnerContext.trusted?(context) &&
        context.owner_brand_assignment_id == identity_authorization.user_id &&
        context.session_id == identity_authorization.session_id &&
        context.brand_id == identity_authorization.brand_id
    end
  end
  private_class_method :matching_context?

  def filter_for_workforce(result:, context:)
    branch_ids = AccessControlComposition.workforce_branch_membership_reader
      .active_for(user_id: context.user_id, brand_id: context.brand_id)
      .map { |membership| membership.fetch(:branch_id) }
    brands = result.directory.brands.filter_map do |brand|
      branches = brand.branches.select { |branch| branch_ids.include?(branch.id) }
      next if branches.empty?

      BrandManagement::Application::Contracts::OperationalContextBrand.new(
        id: brand.id,
        name: brand.name,
        branches:
      )
    end
    return BrandManagement::Application::Contracts::ReadOperationalContextDirectoryResult.not_found if brands.empty?

    BrandManagement::Application::Contracts::ReadOperationalContextDirectoryResult.found(
      BrandManagement::Application::Contracts::OperationalContextDirectory.new(
        id: result.directory.id,
        name: result.directory.name,
        brands:
      )
    )
  end
  private_class_method :filter_for_workforce
end
