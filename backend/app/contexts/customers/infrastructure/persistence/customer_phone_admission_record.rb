module Customers
  module Infrastructure
    module Persistence
      class CustomerPhoneAdmissionRecord < ApplicationRecord
        self.table_name = "customer_phone_admissions"
      end
    end
  end
end
