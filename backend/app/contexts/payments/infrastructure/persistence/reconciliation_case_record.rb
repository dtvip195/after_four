module Payments
  module Infrastructure
    module Persistence
      class ReconciliationCaseRecord < ApplicationRecord
        self.table_name = "payment_reconciliation_cases"

        belongs_to :payment_record,
          class_name: "Payments::Infrastructure::Persistence::PaymentRecord",
          foreign_key: :payment_id
        belongs_to :evidence_record,
          class_name: "Payments::Infrastructure::Persistence::ReconciliationEvidenceRecord",
          foreign_key: :evidence_id

        validates :classification,
          inclusion: { in: Domain::Policies::ReconciliationPolicy::CLASSIFICATIONS }
        validates :status, inclusion: { in: %w[open approved rejected] }
      end
    end
  end
end
