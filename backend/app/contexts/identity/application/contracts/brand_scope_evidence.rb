module Identity
  module Application
    module Contracts
      class BrandScopeEvidence
        attr_reader :brand_id

        def initialize(brand_id:)
          unless brand_id.is_a?(IdentityBrandReference) && brand_id.is_a?(IdentityBrandReference)
            raise ArgumentError, "scope evidence requires Identity-owned references"
          end

          @brand_id = brand_id
          @brand_id = brand_id
          freeze
        end
      end
    end
  end
end
