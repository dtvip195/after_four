module Preparation
  module Application
    module Contracts
      DispatchRecoveryItem = Data.define(
        :dispatch_id,
        :order_id,
        :branch_id,
        :outbox_event_id,
        :ticket_id,
        :classification,
        :overdue,
        :attempt_number,
        :error_code,
        :failure_reference,
        :lease_owner,
        :lease_expires_at,
        :heartbeat_at,
        :quarantine_reason,
        :quarantined_at,
        :requested_at,
        :available_at,
        :observed_at
      )
    end
  end
end
