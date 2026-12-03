module Catalog
  module Infrastructure
    module Persistence
      class BranchMenuRecord < ApplicationRecord
        self.table_name = "catalog_branch_menus"

        validates :organization_id, :brand_id, :branch_id, presence: true
        validates :publication_status, inclusion: { in: %w[draft published] }
        validates :publication_revision,
          numericality: { only_integer: true, greater_than_or_equal_to: 0 }
      end
    end
  end
end
