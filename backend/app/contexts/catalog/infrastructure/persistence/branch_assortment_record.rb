module Catalog
  module Infrastructure
    module Persistence
      class BranchAssortmentRecord < ApplicationRecord
        self.table_name = "catalog_branch_assortments"

        validates :organization_id, :brand_id, :branch_id, :variant_id, presence: true
        validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
      end
    end
  end
end
