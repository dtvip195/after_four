module Payments
  module Infrastructure
    module Persistence
      class ReconciliationBeneficiaryContextRecord < ApplicationRecord
        self.table_name = "payment_reconciliation_beneficiary_contexts"

        belongs_to :evidence_record,
          class_name: "Payments::Infrastructure::Persistence::ReconciliationEvidenceRecord",
          foreign_key: :payment_reconciliation_evidence_id
      end
    end
  end
end
