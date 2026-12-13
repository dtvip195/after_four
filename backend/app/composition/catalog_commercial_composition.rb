require "securerandom"

module CatalogCommercialComposition
  class CancellationAuthorizationResolver
    include Catalog::Application::Ports::AdministrationAuthorizationResolver

    def initialize(context:, correlation_reference:)
      @context = context
      @correlation_reference = correlation_reference
    end

    def resolve(operation:)
      capability = CatalogAdministrationAuthorizationAdapter.capability_for(operation)
      request = Identity::Application::Contracts::OrganizationAuthorizationRequest.new(
        context:,
        capability:,
        correlation_reference:
      )
      result = IdentityComposition.organization_authorization_use_case.call(context:, request:)
      raise Catalog::Application::Errors::AuthorizationDependencyUnavailable if result.dependency_unavailable?
      raise Catalog::Application::Errors::UnauthorizedAdministration unless result.allowed?

      CatalogAdministrationAuthorizationAdapter.new.call(
        identity_authorization: result.authorization,
        operation:
      )
    rescue Identity::Application::Errors::UnexpectedFailure, KeyError, ArgumentError
      raise Catalog::Application::Errors::AuthorizationDependencyUnavailable
    end

    private

    attr_reader :context, :correlation_reference
  end

  module_function

  def scope_for(identity_authorization:, brand_id:, branch_id: nil)
    unless Identity::Application::Contracts::OrganizationAuthorization.trusted?(identity_authorization)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    brand_result = brand_query.call(Organization::Application::Contracts::BrandReference.new(brand_id))
    unless brand_result.resolved? &&
        brand_result.ancestry.organization_id.value == identity_authorization.organization_id
      raise Catalog::Application::Errors::ResourceNotFound
    end

    if branch_id
      branch_result = branch_query.call(Organization::Application::Contracts::BranchReference.new(branch_id))
      unless branch_result.resolved? && branch_result.ancestry.brand_id.value == brand_id &&
          branch_result.ancestry.organization_id.value == identity_authorization.organization_id
        raise Catalog::Application::Errors::ResourceNotFound
      end
    end

    Catalog::Application::Contracts::CatalogScope.new(
      organization_id: identity_authorization.organization_id,
      brand_id:,
      branch_id:
    )
  rescue ArgumentError, Organization::Application::Errors::UnexpectedFailure
    raise Catalog::Application::Errors::ResourceNotFound
  end

  def read(identity_authorization:, scope:)
    authorization = authorization_adapter.call(
      identity_authorization:,
      operation: :catalog_read
    )
    read_query.call(authorization:, scope:)
  end

  def scope_for_context(context:, brand_id:, branch_id: nil)
    unless Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(context)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end
    brand_result = brand_query.call(Organization::Application::Contracts::BrandReference.new(brand_id))
    unless brand_result.resolved? && brand_result.ancestry.organization_id.value == context.organization_id
      raise Catalog::Application::Errors::ResourceNotFound
    end
    if branch_id
      branch_result = branch_query.call(Organization::Application::Contracts::BranchReference.new(branch_id))
      unless branch_result.resolved? &&
          branch_result.ancestry.organization_id.value == context.organization_id &&
          branch_result.ancestry.brand_id.value == brand_id
        raise Catalog::Application::Errors::ResourceNotFound
      end
    end
    Catalog::Application::Contracts::CatalogScope.new(
      organization_id: context.organization_id,
      brand_id:,
      branch_id:
    )
  rescue ArgumentError, Organization::Application::Errors::UnexpectedFailure
    raise Catalog::Application::Errors::ResourceNotFound
  end

  def cancel_price(
    context:, brand_id:, branch_id:, arguments:, session_secret:, correlation_reference:,
    transaction: Platform::AuditEvidence::Infrastructure::OwnedTransaction.new,
    registration_registry: Platform::AuditEvidence::Infrastructure::CatalogRegistrationRegistry.new
  )
    workflow(transaction:, registration_registry:).cancel_price(
      authorization_resolver: CancellationAuthorizationResolver.new(context:, correlation_reference:),
      scope: scope_for_context(context:, brand_id:, branch_id:),
      arguments:,
      session_secret:
    )
  end

  def execute(
    identity_authorization:,
    operation:,
    scope:,
    arguments:,
    session_secret: nil,
    transaction: Platform::AuditEvidence::Infrastructure::OwnedTransaction.new,
    registration_registry: Platform::AuditEvidence::Infrastructure::CatalogRegistrationRegistry.new,
    identifier_source: -> { SecureRandom.uuid }
  )
    authorization = authorization_adapter.call(identity_authorization:, operation:)
    workflow(transaction:, registration_registry:, identifier_source:).call(
      authorization:,
      operation:,
      scope:,
      arguments:,
      session_secret:
    )
  end

  def execute_availability(
    business_authorization:,
    attributes:,
    session_secret:,
    transaction: Platform::AuditEvidence::Infrastructure::OwnedTransaction.new,
    registration_registry: Platform::AuditEvidence::Infrastructure::CatalogRegistrationRegistry.new,
    identifier_source: -> { SecureRandom.uuid }
  )
    scope = scope_for_business_authorization(business_authorization)
    authorization = CatalogAvailabilityAuthorizationAdapter.new.call(
      business_authorization: business_authorization
    )
    workflow(transaction:, registration_registry:, identifier_source:).call(
      authorization: authorization,
      operation: :availability_transition,
      scope: scope,
      arguments: { attributes: attributes },
      session_secret: session_secret
    )
  end

  def workflow(transaction:, registration_registry:, identifier_source: -> { SecureRandom.uuid })
    repository = Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration.new
    Catalog::Application::UseCases::ExecuteCommercialMutation.new(
      unit_of_work: CatalogCommercialTransactionAdapter.new(transaction:),
      mutation_boundary: CatalogRuntimeMutationBoundaryAdapter.new,
      audit_gateway: CatalogCommercialAuditAdapter.new(registration_registry:, identifier_source:),
      master_data: Catalog::Application::UseCases::ManageMasterData.new(repository:),
      modifiers: Catalog::Application::UseCases::ManageModifiers.new(repository:),
      prices: Catalog::Application::UseCases::ManagePrices.new(
        repository:,
        publication_policy: Catalog::Infrastructure::Adapters::UnresolvedPricePublicationPolicy.new
      ),
      branch_menu: Catalog::Application::UseCases::ManageBranchMenu.new(repository:)
    )
  end
  private_class_method :workflow

  def scope_for_business_authorization(authorization)
    unless Identity::Application::Contracts::BusinessAuthorization.trusted?(authorization)
      raise Catalog::Application::Errors::UnauthorizedAdministration
    end

    branch_result = branch_query.call(
      Organization::Application::Contracts::BranchReference.new(authorization.branch_id)
    )
    unless branch_result.resolved? &&
        branch_result.ancestry.organization_id.value == authorization.organization_id
      raise Catalog::Application::Errors::ResourceNotFound
    end

    Catalog::Application::Contracts::CatalogScope.new(
      organization_id: authorization.organization_id,
      brand_id: branch_result.ancestry.brand_id.value,
      branch_id: authorization.branch_id
    )
  rescue ArgumentError, Organization::Application::Errors::UnexpectedFailure
    raise Catalog::Application::Errors::ResourceNotFound
  end
  private_class_method :scope_for_business_authorization

  def read_query
    Catalog::Application::Queries::ReadAdministration.new(
      repository: Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration.new
    )
  end
  private_class_method :read_query

  def authorization_adapter = CatalogAdministrationAuthorizationAdapter.new
  private_class_method :authorization_adapter

  def brand_query
    Organization::Application::Queries::ResolveBrandAncestry.new(
      reader: Organization::Infrastructure::Persistence::ActiveRecordBrandAncestryReader.new
    )
  end
  private_class_method :brand_query

  def branch_query
    Organization::Application::Queries::ResolveBranchAncestry.new(
      reader: Organization::Infrastructure::Persistence::ActiveRecordBranchAncestryReader.new
    )
  end
  private_class_method :branch_query
end
