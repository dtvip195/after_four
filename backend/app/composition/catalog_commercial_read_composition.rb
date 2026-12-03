module CatalogCommercialReadComposition
  module_function

  def scope_for(business_authorization:)
    unless Identity::Application::Contracts::BusinessAuthorization.trusted?(business_authorization)
      raise Catalog::Application::Errors::ResourceNotFound
    end

    branch_result = branch_query.call(
      Organization::Application::Contracts::BranchReference.new(business_authorization.branch_id)
    )
    unless branch_result.resolved? &&
        branch_result.ancestry.organization_id.value == business_authorization.organization_id
      raise Catalog::Application::Errors::ResourceNotFound
    end

    Catalog::Application::Contracts::CatalogScope.new(
      organization_id: business_authorization.organization_id,
      brand_id: branch_result.ancestry.brand_id.value,
      branch_id: business_authorization.branch_id
    )
  rescue ArgumentError, Organization::Application::Errors::UnexpectedFailure
    raise Catalog::Application::Errors::ResourceNotFound
  end

  def quote(scope:, variant_reference:, selections:, at:)
    quote_query.call(scope:, variant_reference:, selections:, at:)
  end

  def menu(scope:, page_request:, at:)
    menu_query.call(scope:, page_request:, at:)
  end

  def quote_query
    Catalog::Application::Queries::QuoteVariantCommercialTerms.new(
      reader: Catalog::Infrastructure::Persistence::ActiveRecordCommercialTermsReader.new
    )
  end
  private_class_method :quote_query

  def menu_query
    Catalog::Application::Queries::ListBranchCommercialMenu.new(
      reader: Catalog::Infrastructure::Persistence::ActiveRecordBranchCommercialMenuReader.new,
      quote_query:
    )
  end
  private_class_method :menu_query

  def branch_query
    Organization::Application::Queries::ResolveBranchAncestry.new(
      reader: Organization::Infrastructure::Persistence::ActiveRecordBranchAncestryReader.new
    )
  end
  private_class_method :branch_query
end
