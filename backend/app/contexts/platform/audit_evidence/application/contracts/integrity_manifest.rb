module Platform
  module AuditEvidence
    module Application
      module Contracts
        IntegrityManifest = Data.define(
          :organization_reference,
          :from_recorded_at,
          :through_recorded_at,
          :event_count,
          :first_event_id,
          :last_event_id,
          :sha256
        )
      end
    end
  end
end
