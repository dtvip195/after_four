module Catalog
  module Application
    module Queries
      class ListBranchActiveCatalog
        Contracts = Application::Contracts
        Resolver = Application::Ports::BranchBrandResolver
        Result = Contracts::ListBranchActiveCatalogResult

        def initialize(branch_brand_resolver:, catalog_query:)
          @branch_brand_resolver = branch_brand_resolver
          @catalog_query = catalog_query
        end

        def call(scope:, page_request:)
          return Result.invalid unless scope.instance_of?(Contracts::BranchCatalogScope)
          return Result.invalid unless page_request.instance_of?(Contracts::BrandActiveCatalogPageRequest)

          resolution = branch_brand_resolver.resolve(scope: scope)
          return Result.inconsistent unless resolution.instance_of?(Resolver::Result)
          return Result.not_found if resolution.not_found?
          return Result.inconsistent if resolution.inconsistent?
          return Result.unavailable(resolution.failure_reference) if resolution.unavailable?
          return Result.inconsistent unless resolution.resolved?

          map_catalog_result(
            catalog_query.call(
              brand_reference: resolution.brand_reference,
              page_request: page_request
            ),
            resolution.brand_reference
          )
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :branch_brand_resolver, :catalog_query

        def map_catalog_result(catalog_result, brand_reference)
          return Result.inconsistent unless catalog_result.instance_of?(Contracts::ListBrandActiveCatalogResult)
          return Result.found(brand_reference: brand_reference, page: catalog_result.page) if catalog_result.found?
          return Result.unavailable(catalog_result.failure_reference) if catalog_result.unavailable?
          return Result.invalid if catalog_result.invalid?

          Result.inconsistent
        end
      end
    end
  end
end
