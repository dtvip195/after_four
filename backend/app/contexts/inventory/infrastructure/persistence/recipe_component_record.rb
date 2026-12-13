module Inventory
  module Infrastructure
    module Persistence
      class RecipeComponentRecord < ApplicationRecord
        self.table_name = "inventory_recipe_components"

        belongs_to :recipe_version,
          class_name: "Inventory::Infrastructure::Persistence::RecipeVersionRecord",
          foreign_key: :inventory_recipe_version_id, inverse_of: :components
        belongs_to :material,
          class_name: "Inventory::Infrastructure::Persistence::MaterialRecord",
          foreign_key: :inventory_material_id
      end
    end
  end
end
