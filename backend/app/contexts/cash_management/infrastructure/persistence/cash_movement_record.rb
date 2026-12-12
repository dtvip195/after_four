module CashManagement
  module Infrastructure
    module Persistence
      class CashMovementRecord < ApplicationRecord
        self.table_name = "cash_movements"

        belongs_to :cash_session_record,
          class_name: "CashManagement::Infrastructure::Persistence::CashSessionRecord",
          foreign_key: :cash_session_id,
          inverse_of: :cash_movement_records
      end
    end
  end
end
