module Operations
  module Infrastructure
    module Persistence
      class ActiveRecordMobileCommandLookup
        EVENT_TYPES = {
          "print_job.submit_to_system_dialog" => "submitted_to_browser",
          "print_job.failed" => "failed",
          "print_job.unknown" => "unknown",
          "print_job.interrupted.mark_unknown" => "unknown"
        }.freeze
        SUPPORTED_OPERATIONS = [ "print_job.create", "print_job.reprint.create", *EVENT_TYPES.keys ].freeze

        def call(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          if operation == "print_job.create" || operation == "print_job.reprint.create"
            print_job(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          else
            print_event(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          end
        end

        private

        def print_job(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          record = PrintJobRecord.find_by(
            organization_id:, branch_id:, requested_by_actor_id: actor_id,
            request_idempotency_key: idempotency_key, source_kind: target["source_kind"], source_id: target["source_id"]
          )
          return unless record
          return if operation == "print_job.create" && record.original_print_job_id.present?
          return if operation == "print_job.reprint.create" && record.original_print_job_id != target["original_print_job_id"]

          { type: "print_job", id: record.id, version: record.lock_version, committed_at: record.requested_at }
        end

        def print_event(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          event = PrintJobEventRecord.find_by(
            organization_id:, branch_id:, actor_id:, idempotency_key:,
            event_type: EVENT_TYPES.fetch(operation), operations_print_job_id: target["print_job_id"]
          )
          return unless event
          record = PrintJobRecord.find_by(id: event.operations_print_job_id, organization_id:, branch_id:)
          return unless record

          { type: "print_job", id: record.id, version: record.lock_version, committed_at: event.occurred_at }
        end
      end
    end
  end
end
