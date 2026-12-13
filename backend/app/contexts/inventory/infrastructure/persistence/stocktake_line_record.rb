module Inventory
  module Infrastructure
    module Persistence
      class StocktakeLineRecord < ApplicationRecord
        self.table_name = "inventory_stocktake_lines"
        self.record_timestamps = false

        belongs_to :stocktake,
          class_name: "Inventory::Infrastructure::Persistence::StocktakeRecord",
          foreign_key: :inventory_stocktake_id, inverse_of: :lines
      end
    end
  end
end
