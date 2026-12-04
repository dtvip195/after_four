require "set"

module PosCatalogContextComposition
  Result = Data.define(:directory, :authorizations)

  module_function

  def read(context:, correlation_source: -> { SecureRandom.uuid }, clock: -> { Time.now.utc })
    unless Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(context)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    evaluated_at = clock.call
    directory_result = CatalogContextDirectoryComposition.read_for_trusted_context(context:)
    return directory_result unless directory_result.found?

    directory = directory_result.directory
    candidate_ids = candidate_branch_ids(context:, directory:, evaluated_at:)
    authorizations = candidate_ids.filter_map do |branch_id|
      branch_reference = Identity::Application::Contracts::IdentityBranchReference.new(branch_id)
      request = Identity::Application::Contracts::BusinessAuthorizationRequest.new(
        context:,
        capability: Identity::Domain::ValueObjects::PosCapability::CATALOG_MENU_READ,
        branch_id: branch_reference,
        resource_branch_id: branch_reference,
        correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(
          correlation_source.call
        )
      )
      result = IdentityComposition.business_authorization_use_case.call(context:, request:)
      result.authorization if result.allowed?
    end
    raise Catalog::Application::Errors::ResourceNotFound if authorizations.empty?

    authorized_ids = authorizations.map(&:branch_id).to_set
    filtered_brands = directory.brands.filter_map do |brand|
      branches = brand.branches.select { |branch| authorized_ids.include?(branch.id) }
      next if branches.empty?

      { id: brand.id, name: brand.name, branches: }
    end
    Result.new(directory: { id: directory.id, name: directory.name, brands: filtered_brands }, authorizations:)
  rescue ArgumentError
    raise Catalog::Application::Errors::ResourceNotFound
  end

  def candidate_branch_ids(context:, directory:, evaluated_at:)
    result = IdentityComposition.effective_role_assignments_query.call(context:, evaluated_at:)
    raise Catalog::Application::Errors::UnexpectedFailure unless result.found?

    roles = result.assignments
    if roles.any? do |role|
      role.role_code.equal?(Identity::Domain::ValueObjects::RoleCode::OWNER) &&
        role.organization_scoped?
    end
      return directory.brands.flat_map { |brand| brand.branches.map(&:id) }
    end

    roles.filter_map do |role|
      next unless role.branch_scoped?
      next unless [
        Identity::Domain::ValueObjects::RoleCode::BRANCH_MANAGER,
        Identity::Domain::ValueObjects::RoleCode::STAFF
      ].include?(role.role_code)

      role.branch_id
    end.uniq
  end
  private_class_method :candidate_branch_ids
end
