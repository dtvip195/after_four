module CashManagement
  module Infrastructure
    module Persistence
      class CashDrawerRecord < ApplicationRecord
        self.table_name = "cash_drawers"

        has_many :cash_session_records,
          class_name: "CashManagement::Infrastructure::Persistence::CashSessionRecord",
          foreign_key: :cash_drawer_id,
          inverse_of: :cash_drawer_record,
          dependent: :restrict_with_exception
      end
    end
  end
end
