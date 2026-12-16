module Identity
  module Infrastructure
    module Adapters
      class BrandBranchScopeAdapter
        include Application::Ports::BranchScope

        IdentityContracts = Application::Contracts
        BrandContracts = BrandManagement::Application::Contracts
        Result = IdentityContracts::BranchScopeResult

        def initialize(brand_query:)
          @brand_query = brand_query
        end

        def call(identity_branch_reference)
          return Result.invalid unless identity_branch_reference.is_a?(IdentityContracts::IdentityBranchReference)

          brand_branch_reference = BrandContracts::BranchReference.new(identity_branch_reference.value)
          brand_result = brand_query.call(brand_branch_reference)
          map_result(brand_result, identity_branch_reference)
        rescue StandardError
          raise Application::Errors::UnexpectedFailure,
            Application::Errors::UnexpectedFailure::MESSAGE,
            [],
            cause: nil
        end

        private

        attr_reader :brand_query

        def map_result(brand_result, requested_branch)
          unless brand_result.is_a?(BrandContracts::ResolveBranchAncestryResult)
            return Result.inconsistent
          end

          return map_resolved(brand_result.ancestry, requested_branch) if brand_result.resolved?
          return Result.not_found if brand_result.not_found?
          return Result.invalid if brand_result.invalid?
          return Result.inconsistent if brand_result.inconsistent?
          return map_unavailable(brand_result.failure_reference) if brand_result.unavailable?

          Result.inconsistent
        end

        def map_resolved(ancestry, requested_branch)
          return Result.inconsistent unless ancestry.is_a?(BrandContracts::BranchAncestry)
          return Result.inconsistent unless valid_brand_ancestry?(ancestry, requested_branch)

          evidence = IdentityContracts::BranchScopeEvidence.new(
            branch_id: IdentityContracts::IdentityBranchReference.new(ancestry.branch_id.value),
            brand_id: IdentityContracts::IdentityBrandReference.new(ancestry.brand_id.value)
          )
          Result.resolved(evidence)
        end

        def valid_brand_ancestry?(ancestry, requested_branch)
          ancestry.branch_id.is_a?(BrandContracts::BranchReference) &&
            ancestry.branch_id.value == requested_branch.value &&
            ancestry.brand_id.is_a?(BrandContracts::BrandReference) &&
            IdentityContracts::IdentityBrandReference.valid_value?(ancestry.brand_id.value)
        end

        def map_unavailable(failure_reference)
          return Result.inconsistent unless failure_reference.is_a?(BrandContracts::SafeFailureReference)
          return Result.inconsistent unless IdentityContracts::SafeFailureReference.valid_value?(failure_reference.value)

          identity_reference = IdentityContracts::SafeFailureReference.new(failure_reference.value)
          Result.unavailable(identity_reference)
        end
      end
    end
  end
end
