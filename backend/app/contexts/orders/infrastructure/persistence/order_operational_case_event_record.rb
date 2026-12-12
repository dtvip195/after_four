module Orders
  module Infrastructure
    module Persistence
      class OrderOperationalCaseEventRecord < ApplicationRecord
        self.table_name = "order_operational_case_events"
      end
    end
  end
end
