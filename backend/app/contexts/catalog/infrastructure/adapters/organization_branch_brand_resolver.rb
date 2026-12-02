module Catalog
  module Infrastructure
    module Adapters
      class OrganizationBranchBrandResolver
        include Application::Ports::BranchBrandResolver

        CatalogContracts = Application::Contracts
        OrganizationContracts = Organization::Application::Contracts
        Result = Application::Ports::BranchBrandResolver::Result

        def initialize(organization_query:)
          @organization_query = organization_query
        end

        def resolve(scope:)
          unless scope.instance_of?(CatalogContracts::BranchCatalogScope)
            raise ArgumentError, "scope must be a Catalog Branch scope"
          end

          organization_result = organization_query.call(
            OrganizationContracts::BranchReference.new(scope.branch_id)
          )
          map_result(organization_result, scope)
        rescue StandardError, NotImplementedError
          raise Application::Errors::UnexpectedFailure,
            Application::Errors::UnexpectedFailure::MESSAGE,
            [],
            cause: nil
        end

        private

        attr_reader :organization_query

        def map_result(organization_result, scope)
          unless organization_result.instance_of?(OrganizationContracts::ResolveBranchAncestryResult)
            return Result.inconsistent
          end

          return map_ancestry(organization_result.ancestry, scope) if organization_result.resolved?
          return Result.not_found if organization_result.not_found?
          return map_unavailable(organization_result.failure_reference) if organization_result.unavailable?

          Result.inconsistent
        end

        def map_ancestry(ancestry, scope)
          return Result.inconsistent unless ancestry.instance_of?(OrganizationContracts::BranchAncestry)
          return Result.inconsistent unless ancestry.branch_id.value == scope.branch_id
          return Result.inconsistent unless ancestry.organization_id.value == scope.organization_id

          Result.resolved(CatalogContracts::BrandReference.new(ancestry.brand_id.value))
        end

        def map_unavailable(reference)
          return Result.inconsistent unless reference.instance_of?(OrganizationContracts::SafeFailureReference)

          Result.unavailable(CatalogContracts::SafeFailureReference.new(reference.value))
        end
      end
    end
  end
end
