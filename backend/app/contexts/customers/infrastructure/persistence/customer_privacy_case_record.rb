module Customers
  module Infrastructure
    module Persistence
      class CustomerPrivacyCaseRecord < ApplicationRecord
        self.table_name = "customer_privacy_cases"
      end
    end
  end
end
