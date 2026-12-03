module Platform
  module AuditEvidence
    module Infrastructure
      class ActiveRecordAppendReceiptReader
        include Application::Ports::AppendReceiptReader

        def find(lookup)
          record = Persistence::OrganizationEventRecord.find_by(
            organization_id: lookup.organization_id,
            producer_key: lookup.producer_key,
            idempotency_key: lookup.stable_attempt_key
          )
          return unless record

          Application::Contracts::PendingAppendReceipt.new(
            event_id: record.id,
            recorded_at: record.recorded_at,
            registration_id: record.registration_id,
            producer_key: record.producer_key,
            event_type: record.event_type,
            event_version: record.event_version,
            stable_attempt_key: lookup.stable_attempt_key,
            disposition: :matched_existing_in_current_snapshot
          )
        rescue ActiveRecord::ActiveRecordError, ArgumentError
          raise Application::Ports::AppendReceiptReader::Unavailable
        end
      end
    end
  end
end
