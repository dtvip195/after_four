require "set"

module PosCatalogContextComposition
  Result = Data.define(:directory, :authorizations, :capabilities_by_branch)

  module_function

  def read(context:, correlation_source: -> { SecureRandom.uuid }, clock: -> { Time.now.utc })
    unless Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(context)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    evaluated_at = clock.call
    directory_result = CatalogContextDirectoryComposition.read_for_trusted_context(context:)
    return directory_result unless directory_result.found?

    directory = directory_result.directory
    memberships = active_memberships(context:)
    authorizations = memberships.filter_map do |membership|
      branch_id = membership.fetch(:branch_id)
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
    Result.new(
      directory: { id: directory.id, name: directory.name, brands: filtered_brands },
      authorizations:,
      capabilities_by_branch: authorizations.to_h do |authorization|
        membership = memberships.find do |candidate|
          candidate.fetch(:branch_id) == authorization.branch_id
        end
        [ authorization.branch_id, membership.fetch(:capability_codes) ]
      end
    )
  rescue ArgumentError
    raise Catalog::Application::Errors::ResourceNotFound
  end

  def active_memberships(context:)
    AccessControl::Infrastructure::Adapters::ActiveRecordWorkforceBranchMembershipReader.new
      .active_for(user_id: context.user_id, brand_id: context.brand_id)
  end
  private_class_method :active_memberships
end
