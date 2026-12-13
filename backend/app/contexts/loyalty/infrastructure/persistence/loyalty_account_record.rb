module Loyalty
  module Infrastructure
    module Persistence
      class LoyaltyAccountRecord < ApplicationRecord
        self.table_name = "loyalty_accounts"
      end
    end
  end
end
