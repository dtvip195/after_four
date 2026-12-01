module Platform
  module AuditEvidence
    module Application
      module Contracts
        ExportPackage = Data.define(
          :organization_reference,
          :from_recorded_at,
          :through_recorded_at,
          :event_count,
          :sha256,
          :jsonl
        )
      end
    end
  end
end
