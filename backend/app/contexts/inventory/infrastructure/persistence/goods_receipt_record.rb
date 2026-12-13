module Inventory
  module Infrastructure
    module Persistence
      class GoodsReceiptRecord < ApplicationRecord
        self.table_name = "inventory_goods_receipts"

        has_many :lines,
          class_name: "Inventory::Infrastructure::Persistence::GoodsReceiptLineRecord",
          foreign_key: :inventory_goods_receipt_id, inverse_of: :goods_receipt,
          dependent: :restrict_with_exception
      end
    end
  end
end
