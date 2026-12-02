module Catalog
  module Application
    module Contracts
      class BranchCatalogScope
        attr_reader :organization_id, :branch_id

        def initialize(organization_id:, branch_id:)
          unless organization_id.is_a?(String) && branch_id.is_a?(String) &&
              BrandReference::UUID_PATTERN.match?(organization_id) &&
              BrandReference::UUID_PATTERN.match?(branch_id)
            raise ArgumentError, "Branch Catalog scope must use canonical UUIDs"
          end

          @organization_id = organization_id.dup.freeze
          @branch_id = branch_id.dup.freeze
          freeze
        end
      end
    end
  end
end
