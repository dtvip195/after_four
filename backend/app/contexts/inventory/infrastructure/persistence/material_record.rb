module Inventory
  module Infrastructure
    module Persistence
      class MaterialRecord < ApplicationRecord
        self.table_name = "inventory_materials"

        has_one :position, class_name: "Inventory::Infrastructure::Persistence::PositionRecord",
          foreign_key: :inventory_material_id, inverse_of: :material

        validates :code, :name, :material_kind, :category, :base_unit, :purchase_unit,
          :purchase_to_base_factor, :provenance_classification, :provenance_reference,
          :created_by_actor_id, presence: true
      end
    end
  end
end
