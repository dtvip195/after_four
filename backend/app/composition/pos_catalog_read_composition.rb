module PosCatalogReadComposition
  module_function

  def query
    Catalog::Application::Queries::ListBranchActiveCatalog.new(
      branch_brand_resolver: Catalog::Infrastructure::Adapters::OrganizationBranchBrandResolver.new(
        organization_query: Organization::Application::Queries::ResolveBranchAncestry.new(
          reader: Organization::Infrastructure::Persistence::ActiveRecordBranchAncestryReader.new
        )
      ),
      catalog_query: Catalog::Application::Queries::ListBrandActiveCatalog.new(
        reader: Catalog::Infrastructure::Persistence::ActiveRecordBrandActiveCatalogReader.new
      )
    )
  end

  def effective_price_query
    Catalog::Application::Queries::ResolveEffectiveVariantPrice.new(
      reader: Catalog::Infrastructure::Persistence::ActiveRecordEffectiveVariantPriceReader.new
    )
  end
end
