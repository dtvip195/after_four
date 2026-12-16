module Catalog
  module Application
    module Contracts
      class BranchCatalogScope
        attr_reader :brand_id, :branch_id

        def initialize(brand_id:, branch_id:)
          unless brand_id.is_a?(String) && branch_id.is_a?(String) &&
              BrandReference::UUID_PATTERN.match?(brand_id) &&
              BrandReference::UUID_PATTERN.match?(branch_id)
            raise ArgumentError, "Branch Catalog scope must use canonical UUIDs"
          end

          @brand_id = brand_id.dup.freeze
          @branch_id = branch_id.dup.freeze
          freeze
        end
      end
    end
  end
end
