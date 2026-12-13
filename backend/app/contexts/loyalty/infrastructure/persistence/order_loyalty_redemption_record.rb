module Loyalty
  module Infrastructure
    module Persistence
      class OrderLoyaltyRedemptionRecord < ApplicationRecord
        self.table_name = "order_loyalty_redemptions"
      end
    end
  end
end
