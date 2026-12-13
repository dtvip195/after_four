module Loyalty
  module Infrastructure
    module Persistence
      class LoyaltyLedgerEntryRecord < ApplicationRecord
        self.table_name = "loyalty_ledger_entries"
      end
    end
  end
end
