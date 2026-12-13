module Inventory
  module Infrastructure
    module Persistence
      class WasteEventRecord < ApplicationRecord
        self.table_name = "inventory_waste_events"
        self.record_timestamps = false
      end
    end
  end
end
