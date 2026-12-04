module Orders
  module Infrastructure
    module Persistence
      class OrderRepricingAcceptanceRecord < ApplicationRecord
        self.table_name = "order_repricing_acceptances"
      end
    end
  end
end
