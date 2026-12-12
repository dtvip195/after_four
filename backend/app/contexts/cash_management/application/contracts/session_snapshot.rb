module CashManagement
  module Application
    module Contracts
      SessionSnapshot = Data.define(
        :id, :organization_id, :branch_id, :drawer_id, :operating_day, :sequence,
        :status, :custodian_actor_id, :opening_expected_amount, :opening_counted_amount,
        :expected_amount, :closing_counted_amount, :variance_amount, :count_reason,
        :discrepancy_disposition, :forced_close, :forced_close_reason,
        :opened_at, :counted_at, :closed_at, :movement_count, :pending_handover
      )
    end
  end
end
