module Payments
  module Infrastructure
    module Persistence
      class RefundApprovalRecord < ApplicationRecord
        self.table_name = "payment_refund_approvals"

        belongs_to :refund_record,
          class_name: "Payments::Infrastructure::Persistence::RefundRecord",
          foreign_key: :payment_refund_id,
          inverse_of: :approval_record
      end
    end
  end
end
