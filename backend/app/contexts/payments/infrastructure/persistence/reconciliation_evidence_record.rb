module Payments
  module Infrastructure
    module Persistence
      class ReconciliationEvidenceRecord < ApplicationRecord
        self.table_name = "payment_reconciliation_evidence"

        belongs_to :payment_record,
          class_name: "Payments::Infrastructure::Persistence::PaymentRecord",
          foreign_key: :payment_id

        validates :source_type, inclusion: { in: Domain::Policies::ReconciliationPolicy::SOURCES }
        validates :classification,
          inclusion: { in: Domain::Policies::ReconciliationPolicy::CLASSIFICATIONS }
      end
    end
  end
end
