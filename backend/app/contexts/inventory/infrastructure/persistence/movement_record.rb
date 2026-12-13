module Inventory
  module Infrastructure
    module Persistence
      class MovementRecord < ApplicationRecord
        self.table_name = "inventory_movements"
        self.record_timestamps = false

        belongs_to :material,
          class_name: "Inventory::Infrastructure::Persistence::MaterialRecord",
          foreign_key: :inventory_material_id
      end
    end
  end
end
