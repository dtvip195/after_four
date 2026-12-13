module Orders
  module Infrastructure
    module Persistence
      class OrderCancellationCaseRecord < ApplicationRecord
        self.table_name = "order_cancellation_cases"

        has_many :event_records,
          class_name: "Orders::Infrastructure::Persistence::OrderOperationalCaseEventRecord",
          foreign_key: :order_cancellation_case_id,
          dependent: :restrict_with_exception
      end
    end
  end
end
