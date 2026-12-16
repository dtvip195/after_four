module Identity
  module Infrastructure
    module Adapters
      class BrandScopeAdapter
        include Application::Ports::BrandScope

        IdentityContracts = Application::Contracts
        BrandContracts = BrandManagement::Application::Contracts
        Result = IdentityContracts::BrandScopeResult

        def initialize(brand_query:)
          @brand_query = brand_query
        end

        def call(identity_brand_reference)
          return Result.invalid unless identity_brand_reference.is_a?(IdentityContracts::IdentityBrandReference)

          brand_brand_reference = BrandContracts::BrandReference.new(identity_brand_reference.value)
          brand_result = brand_query.call(brand_brand_reference)
          map_result(brand_result, identity_brand_reference)
        rescue StandardError
          raise Application::Errors::UnexpectedFailure,
            Application::Errors::UnexpectedFailure::MESSAGE,
            [],
            cause: nil
        end

        private

        attr_reader :brand_query

        def map_result(brand_result, requested_brand)
          unless brand_result.is_a?(BrandContracts::ResolveBrandAncestryResult)
            return Result.inconsistent
          end

          return map_resolved(brand_result.ancestry, requested_brand) if brand_result.resolved?
          return Result.not_found if brand_result.not_found?
          return Result.invalid if brand_result.invalid?
          return Result.inconsistent if brand_result.inconsistent?
          return map_unavailable(brand_result.failure_reference) if brand_result.unavailable?

          Result.inconsistent
        end

        def map_resolved(ancestry, requested_brand)
          return Result.inconsistent unless ancestry.is_a?(BrandContracts::BrandAncestry)
          return Result.inconsistent unless valid_brand_ancestry?(ancestry, requested_brand)

          evidence = IdentityContracts::BrandScopeEvidence.new(
            brand_id: IdentityContracts::IdentityBrandReference.new(ancestry.brand_id.value)
          )
          Result.resolved(evidence)
        end

        def valid_brand_ancestry?(ancestry, requested_brand)
          ancestry.brand_id.is_a?(BrandContracts::BrandReference) &&
            ancestry.brand_id.value == requested_brand.value &&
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
