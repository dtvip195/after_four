module CashManagement
  module Infrastructure
    module Persistence
      class CashHandoverRecord < ApplicationRecord
        self.table_name = "cash_handovers"
      end
    end
  end
end
