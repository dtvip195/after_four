module Inventory
  module Infrastructure
    module Persistence
      class GoodsReceiptLineRecord < ApplicationRecord
        self.table_name = "inventory_goods_receipt_lines"
        self.record_timestamps = false

        belongs_to :goods_receipt,
          class_name: "Inventory::Infrastructure::Persistence::GoodsReceiptRecord",
          foreign_key: :inventory_goods_receipt_id, inverse_of: :lines
      end
    end
  end
end
