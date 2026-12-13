module Customers
  module Infrastructure
    module Persistence
      class CustomerServiceNoteRecord < ApplicationRecord
        self.table_name = "customer_service_notes"
      end
    end
  end
end
