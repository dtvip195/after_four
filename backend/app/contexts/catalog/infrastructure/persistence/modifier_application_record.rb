module Catalog
  module Infrastructure
    module Persistence
      class ModifierApplicationRecord < ApplicationRecord
        self.table_name = "catalog_modifier_applications"

        validates :brand_id, :modifier_group_id, :product_id, presence: true
        validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
      end
    end
  end
end
