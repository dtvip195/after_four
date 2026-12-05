module Payments
  module Infrastructure
    module Persistence
      class RefundRecord < ApplicationRecord
        self.table_name = "payment_refunds"

        belongs_to :payment_record, class_name: "Payments::Infrastructure::Persistence::PaymentRecord",
          foreign_key: :payment_id, inverse_of: false
        has_one :approval_record,
          class_name: "Payments::Infrastructure::Persistence::RefundApprovalRecord",
          foreign_key: :payment_refund_id,
          inverse_of: :refund_record,
          dependent: :restrict_with_exception
        has_many :execution_attempt_records,
          -> { order(:attempt_sequence) },
          class_name: "Payments::Infrastructure::Persistence::RefundExecutionAttemptRecord",
          foreign_key: :payment_refund_id,
          inverse_of: :refund_record,
          dependent: :restrict_with_exception
      end
    end
  end
end
