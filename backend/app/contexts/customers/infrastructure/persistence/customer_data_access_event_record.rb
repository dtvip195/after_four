module Customers
  module Infrastructure
    module Persistence
      class CustomerDataAccessEventRecord < ApplicationRecord
        self.table_name = "customer_data_access_events"
      end
    end
  end
end
