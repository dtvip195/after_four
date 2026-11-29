module Platform
  module AuditEvidence
    module Application
      module Contracts
        PendingAppendReceipt = Data.define(
          :event_id,
          :recorded_at,
          :registration_id,
          :producer_key,
          :event_type,
          :event_version,
          :stable_attempt_key,
          :disposition
        )
      end
    end
  end
end
