module Inventory
  module Infrastructure
    module Persistence
      class SupplierRecord < ApplicationRecord
        self.table_name = "inventory_suppliers"

        validates :code, :name, :provenance_classification, :created_by_actor_id, presence: true
      end
    end
  end
end
