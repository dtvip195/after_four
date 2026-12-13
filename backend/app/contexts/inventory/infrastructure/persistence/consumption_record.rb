module Inventory
  module Infrastructure
    module Persistence
      class ConsumptionRecord < ApplicationRecord
        self.table_name = "inventory_consumptions"
        self.record_timestamps = false

        has_many :lines,
          class_name: "Inventory::Infrastructure::Persistence::ConsumptionLineRecord",
          foreign_key: :inventory_consumption_id, inverse_of: :consumption,
          dependent: :restrict_with_exception
      end
    end
  end
end
