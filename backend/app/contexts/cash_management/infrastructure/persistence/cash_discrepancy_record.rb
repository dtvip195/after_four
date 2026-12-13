module CashManagement
  module Infrastructure
    module Persistence
      class CashDiscrepancyRecord < ApplicationRecord
        self.table_name = "cash_discrepancies"

        belongs_to :cash_session_record,
          class_name: "CashManagement::Infrastructure::Persistence::CashSessionRecord",
          foreign_key: :cash_session_id,
          inverse_of: :cash_discrepancy_records
      end
    end
  end
end
