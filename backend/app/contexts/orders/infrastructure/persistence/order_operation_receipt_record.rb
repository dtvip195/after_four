module Orders
  module Infrastructure
    module Persistence
      class OrderOperationReceiptRecord < ApplicationRecord
        self.table_name = "order_operation_receipts"
      end
    end
  end
end
