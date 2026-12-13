module Inventory
  module Infrastructure
    module Persistence
      class StocktakeRecord < ApplicationRecord
        self.table_name = "inventory_stocktakes"

        has_many :lines,
          class_name: "Inventory::Infrastructure::Persistence::StocktakeLineRecord",
          foreign_key: :inventory_stocktake_id, inverse_of: :stocktake,
          dependent: :restrict_with_exception
      end
    end
  end
end
