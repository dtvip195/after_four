module PosCatalogReadComposition
  module_function

  def query
    Catalog::Application::Queries::ListBranchActiveCatalog.new(
      branch_brand_resolver: Catalog::Infrastructure::Adapters::BrandBranchBrandResolver.new(
        brand_query: BrandManagement::Application::Queries::ResolveBranchAncestry.new(
          reader: BrandManagement::Infrastructure::Persistence::ActiveRecordBranchAncestryReader.new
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
