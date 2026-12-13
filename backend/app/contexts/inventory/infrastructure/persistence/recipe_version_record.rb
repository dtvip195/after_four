module Inventory
  module Infrastructure
    module Persistence
      class RecipeVersionRecord < ApplicationRecord
        self.table_name = "inventory_recipe_versions"

        has_many :components,
          class_name: "Inventory::Infrastructure::Persistence::RecipeComponentRecord",
          foreign_key: :inventory_recipe_version_id, inverse_of: :recipe_version,
          dependent: :restrict_with_exception

        validates :catalog_variant_id, :version_number, :status, :yield_quantity, :yield_unit,
          :servings_yield, :evidence_reference, :created_by_actor_id, presence: true
      end
    end
  end
end
