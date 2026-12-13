module Loyalty
  module Infrastructure
    module Persistence
      class LoyaltyAdjustmentRequestRecord < ApplicationRecord
        self.table_name = "loyalty_adjustment_requests"
      end
    end
  end
end
