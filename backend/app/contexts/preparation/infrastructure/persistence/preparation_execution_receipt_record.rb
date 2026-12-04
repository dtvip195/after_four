module Preparation
  module Infrastructure
    module Persistence
      class PreparationExecutionReceiptRecord < ApplicationRecord
        self.table_name = "preparation_execution_receipts"
      end
    end
  end
end
