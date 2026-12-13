module Customers
  module Infrastructure
    module Persistence
      class CustomerProfileRecord < ApplicationRecord
        self.table_name = "customer_profiles"
      end
    end
  end
end
