module Inventory
  module Infrastructure
    module Persistence
      class PositionRecord < ApplicationRecord
        self.table_name = "inventory_positions"

        belongs_to :material,
          class_name: "Inventory::Infrastructure::Persistence::MaterialRecord",
          foreign_key: :inventory_material_id, inverse_of: :position
      end
    end
  end
end
