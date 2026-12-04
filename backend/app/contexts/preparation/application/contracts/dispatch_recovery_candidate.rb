module Preparation
  module Application
    module Contracts
      DispatchRecoveryCandidate = Data.define(
        :cursor_sort_at,
        :cursor_source_kind,
        :cursor_source_id,
        :dispatch_id,
        :order_id,
        :branch_id,
        :dispatch_status,
        :requested_at,
        :outbox_event_id,
        :outbox_status,
        :available_at,
        :ticket_id,
        :attempt_number,
        :attempt_status,
        :attempt_started_at,
        :attempt_completed_at,
        :failure_classification,
        :error_code,
        :failure_reference,
        :lease_owner,
        :lease_expires_at,
        :heartbeat_at,
        :quarantine_reason,
        :quarantined_at
      )
    end
  end
end
