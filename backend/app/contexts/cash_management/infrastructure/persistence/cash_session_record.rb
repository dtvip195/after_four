module CashManagement
  module Infrastructure
    module Persistence
      class CashSessionRecord < ApplicationRecord
        self.table_name = "cash_sessions"

        belongs_to :cash_drawer_record,
          class_name: "CashManagement::Infrastructure::Persistence::CashDrawerRecord",
          foreign_key: :cash_drawer_id,
          inverse_of: :cash_session_records
        has_many :cash_movement_records,
          class_name: "CashManagement::Infrastructure::Persistence::CashMovementRecord",
          foreign_key: :cash_session_id,
          inverse_of: :cash_session_record,
          dependent: :restrict_with_exception
        has_many :cash_count_records,
          class_name: "CashManagement::Infrastructure::Persistence::CashCountRecord",
          foreign_key: :cash_session_id,
          inverse_of: :cash_session_record,
          dependent: :restrict_with_exception
        has_many :cash_discrepancy_records,
          class_name: "CashManagement::Infrastructure::Persistence::CashDiscrepancyRecord",
          foreign_key: :cash_session_id,
          inverse_of: :cash_session_record,
          dependent: :restrict_with_exception

        validates :organization_id, :branch_id, :cash_drawer_id, :operating_day, :sequence,
          :status, :custodian_actor_id, :opening_expected_amount, :opening_counted_amount,
          :opened_at, :open_idempotency_key, presence: true
      end
    end
  end
end
