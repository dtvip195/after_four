module Orders
  module Infrastructure
    module Persistence
      class OrderTableReferenceChangeRecord < ApplicationRecord
        self.table_name = "order_table_reference_changes"

        belongs_to :order_record, class_name: "Orders::Infrastructure::Persistence::OrderRecord",
          foreign_key: :order_id, inverse_of: false
      end
    end
  end
end
