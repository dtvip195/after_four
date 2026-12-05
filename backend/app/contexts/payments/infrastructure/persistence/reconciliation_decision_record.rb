module Payments
  module Infrastructure
    module Persistence
      class ReconciliationDecisionRecord < ApplicationRecord
        self.table_name = "payment_reconciliation_decisions"

        belongs_to :reconciliation_case_record,
          class_name: "Payments::Infrastructure::Persistence::ReconciliationCaseRecord",
          foreign_key: :payment_reconciliation_case_id
        belongs_to :evidence_record,
          class_name: "Payments::Infrastructure::Persistence::ReconciliationEvidenceRecord",
          foreign_key: :evidence_id

        validates :decision, inclusion: { in: %w[approved rejected reopened] }
      end
    end
  end
end
