module Operations
  module Infrastructure
    module Persistence
      class ActiveRecordPrintJobRepository
        include Application::Ports::PrintJobRepository
        Port = Application::Ports::PrintJobRepository

        def list(organization_id:, branch_id:, limit: 50)
          PrintJobRecord.where(organization_id: organization_id, branch_id: branch_id)
            .order(requested_at: :desc, id: :desc).limit(limit).map { |record| snapshot(record) }
        end

        def find(organization_id:, branch_id:, id:)
          record = PrintJobRecord.find_by(
            organization_id: organization_id, branch_id: branch_id, id: id
          )
          record && snapshot(record)
        end

        def find_event(branch_id:, event_type:, idempotency_key:)
          record = PrintJobEventRecord.find_by(
            branch_id: branch_id, event_type: event_type, idempotency_key: idempotency_key
          )
          record && Port::Event.new(
            job_id: record.operations_print_job_id.to_s,
            event_type: record.event_type,
            actor_id: record.actor_id.to_s,
            idempotency_key: record.idempotency_key,
            reason: record.reason
          )
        end

        def create(
          id:, organization_id:, branch_id:, original_print_job_id:, source_kind:, source_id:,
          source_number:, intended_destination:, document_snapshot:, document_fingerprint:,
          reprint_reason:, actor_id:, idempotency_key:, occurred_at:
        )
          record = nil
          PrintJobRecord.transaction do
            record = PrintJobRecord.create!(
              id: id,
              organization_id: organization_id,
              branch_id: branch_id,
              original_print_job_id: original_print_job_id,
              source_kind: source_kind,
              source_id: source_id,
              source_number: source_number,
              intended_destination: intended_destination,
              document_snapshot: document_snapshot,
              document_fingerprint: document_fingerprint,
              reprint_reason: reprint_reason,
              status: "requested",
              requested_by_actor_id: actor_id,
              request_idempotency_key: idempotency_key,
              requested_at: occurred_at,
              lock_version: 0,
              created_at: occurred_at,
              updated_at: occurred_at
            )
            append_event(
              record: record, event_type: "requested", actor_id: actor_id,
              idempotency_key: idempotency_key, reason: reprint_reason, occurred_at: occurred_at
            )
          end
          snapshot(record)
        rescue ActiveRecord::RecordNotUnique
          raise Port::DuplicateRequest
        end

        def transition(
          organization_id:, branch_id:, id:, event_type:, actor_id:, reason:,
          expected_version:, idempotency_key:, occurred_at:
        )
          result = nil
          PrintJobRecord.transaction do
            record = PrintJobRecord.lock.find_by(
              organization_id: organization_id, branch_id: branch_id, id: id
            )
            raise Port::NotFound unless record
            raise Port::Stale.new(record.lock_version) unless record.lock_version == expected_version

            aggregate = aggregate(record)
            case event_type
            when "submitted_to_browser"
              aggregate.submit_to_browser(actor_id: actor_id, expected_version: expected_version, now: occurred_at)
            when "operator_confirmed"
              aggregate.confirm_output(actor_id: actor_id, expected_version: expected_version, now: occurred_at)
            when "failed"
              aggregate.fail(actor_id: actor_id, expected_version: expected_version, now: occurred_at)
            when "unknown"
              aggregate.mark_unknown(actor_id: actor_id, expected_version: expected_version, now: occurred_at)
            when "fallback_used"
              aggregate.use_fallback(actor_id: actor_id, expected_version: expected_version, now: occurred_at)
            else
              raise ArgumentError, "Print Job event is invalid"
            end
            if %w[failed unknown fallback_used].include?(event_type) && reason.to_s.strip.empty?
              raise ArgumentError, "Print outcome reason is required"
            end
            record.update!(
              status: aggregate.status,
              submitted_at: aggregate.submitted_at,
              completed_at: aggregate.completed_at
            )
            append_event(
              record: record, event_type: event_type, actor_id: actor_id,
              idempotency_key: idempotency_key, reason: normalize_reason(reason),
              occurred_at: occurred_at
            )
            result = snapshot(record)
          end
          result
        rescue ActiveRecord::RecordNotUnique
          raise Port::DuplicateRequest
        end

        private

        def aggregate(record)
          Domain::Aggregates::PrintJob.new(
            id: record.id.to_s,
            branch_id: record.branch_id.to_s,
            source_kind: record.source_kind,
            source_id: record.source_id.to_s,
            requested_by_actor_id: record.requested_by_actor_id.to_s,
            requested_at: record.requested_at,
            status: record.status,
            lock_version: record.lock_version,
            submitted_at: record.submitted_at,
            completed_at: record.completed_at
          )
        end

        def append_event(record:, event_type:, actor_id:, idempotency_key:, reason:, occurred_at:)
          PrintJobEventRecord.create!(
            id: SecureRandom.uuid,
            organization_id: record.organization_id,
            branch_id: record.branch_id,
            operations_print_job_id: record.id,
            event_type: event_type,
            actor_id: actor_id,
            idempotency_key: idempotency_key,
            reason: reason,
            occurred_at: occurred_at,
            created_at: occurred_at
          )
        end

        def snapshot(record)
          latest_reason = PrintJobEventRecord.where(operations_print_job_id: record.id)
            .where.not(reason: nil).order(occurred_at: :desc, id: :desc).pick(:reason)
          Port::Snapshot.new(
            id: record.id.to_s,
            organization_id: record.organization_id.to_s,
            branch_id: record.branch_id.to_s,
            original_print_job_id: record.original_print_job_id&.to_s,
            source_kind: record.source_kind,
            source_id: record.source_id.to_s,
            source_number: record.source_number,
            intended_destination: record.intended_destination,
            document_snapshot: record.document_snapshot,
            document_fingerprint: record.document_fingerprint,
            reprint_reason: record.reprint_reason,
            status: record.status,
            requested_by_actor_id: record.requested_by_actor_id.to_s,
            requested_at: record.requested_at,
            submitted_at: record.submitted_at,
            completed_at: record.completed_at,
            version: record.lock_version,
            latest_reason: latest_reason
          )
        end

        def normalize_reason(reason)
          return nil if reason.nil? || reason.to_s.strip.empty?

          value = reason.to_s.strip.gsub(/\s+/, " ")
          raise ArgumentError, "Print outcome reason is too long" if value.length > 500

          value
        end
      end
    end
  end
end
