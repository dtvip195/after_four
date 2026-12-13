module Inventory
  module Infrastructure
    module Persistence
      class ConsumptionLineRecord < ApplicationRecord
        self.table_name = "inventory_consumption_lines"
        self.record_timestamps = false

        belongs_to :consumption,
          class_name: "Inventory::Infrastructure::Persistence::ConsumptionRecord",
          foreign_key: :inventory_consumption_id, inverse_of: :lines
      end
    end
  end
end
