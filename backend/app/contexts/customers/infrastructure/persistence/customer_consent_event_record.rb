module Customers
  module Infrastructure
    module Persistence
      class CustomerConsentEventRecord < ApplicationRecord
        self.table_name = "customer_consent_events"
      end
    end
  end
end
