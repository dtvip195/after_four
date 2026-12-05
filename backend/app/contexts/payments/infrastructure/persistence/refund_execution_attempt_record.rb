module Payments
  module Infrastructure
    module Persistence
      class RefundExecutionAttemptRecord < ApplicationRecord
        self.table_name = "payment_refund_execution_attempts"

        belongs_to :refund_record,
          class_name: "Payments::Infrastructure::Persistence::RefundRecord",
          foreign_key: :payment_refund_id,
          inverse_of: :execution_attempt_records
      end
    end
  end
end
