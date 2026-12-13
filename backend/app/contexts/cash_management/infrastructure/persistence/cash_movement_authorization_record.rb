module CashManagement
  module Infrastructure
    module Persistence
      class CashMovementAuthorizationRecord < ApplicationRecord
        self.table_name = "cash_movement_authorizations"

        belongs_to :cash_session_record,
          class_name: "CashManagement::Infrastructure::Persistence::CashSessionRecord",
          foreign_key: :cash_session_id
      end
    end
  end
end
