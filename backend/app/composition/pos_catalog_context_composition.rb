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
    roles = Identity::Infrastructure::Persistence::RoleAssignmentRecord.where(
      user_id: context.user_id,
      organization_id: context.organization_id,
      terminated_at: nil
    ).where("effective_from <= ?", evaluated_at)
      .where("effective_until IS NULL OR effective_until > ?", evaluated_at)

    if roles.where(role_code: "owner", brand_id: nil, branch_id: nil).exists?
      return directory.brands.flat_map { |brand| brand.branches.map(&:id) }
    end

    roles.where(role_code: %w[branch_manager staff]).where.not(branch_id: nil).distinct.pluck(:branch_id)
  end
  private_class_method :candidate_branch_ids
end
