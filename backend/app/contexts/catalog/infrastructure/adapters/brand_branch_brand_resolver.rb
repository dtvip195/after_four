module Catalog
  module Infrastructure
    module Adapters
      class BrandBranchBrandResolver
        include Application::Ports::BranchBrandResolver

        CatalogContracts = Application::Contracts
        BrandContracts = BrandManagement::Application::Contracts
        Result = Application::Ports::BranchBrandResolver::Result

        def initialize(brand_query:)
          @brand_query = brand_query
        end

        def resolve(scope:)
          unless scope.instance_of?(CatalogContracts::BranchCatalogScope)
            raise ArgumentError, "scope must be a Catalog Branch scope"
          end

          brand_result = brand_query.call(
            BrandContracts::BranchReference.new(scope.branch_id)
          )
          map_result(brand_result, scope)
        rescue StandardError, NotImplementedError
          raise Application::Errors::UnexpectedFailure,
            Application::Errors::UnexpectedFailure::MESSAGE,
            [],
            cause: nil
        end

        private

        attr_reader :brand_query

        def map_result(brand_result, scope)
          unless brand_result.instance_of?(BrandContracts::ResolveBranchAncestryResult)
            return Result.inconsistent
          end

          return map_ancestry(brand_result.ancestry, scope) if brand_result.resolved?
          return Result.not_found if brand_result.not_found?
          return map_unavailable(brand_result.failure_reference) if brand_result.unavailable?

          Result.inconsistent
        end

        def map_ancestry(ancestry, scope)
          return Result.inconsistent unless ancestry.instance_of?(BrandContracts::BranchAncestry)
          return Result.inconsistent unless ancestry.branch_id.value == scope.branch_id
          return Result.inconsistent unless ancestry.brand_id.value == scope.brand_id

          Result.resolved(CatalogContracts::BrandReference.new(ancestry.brand_id.value))
        end

        def map_unavailable(reference)
          return Result.inconsistent unless reference.instance_of?(BrandContracts::SafeFailureReference)

          Result.unavailable(CatalogContracts::SafeFailureReference.new(reference.value))
        end
      end
    end
  end
end
