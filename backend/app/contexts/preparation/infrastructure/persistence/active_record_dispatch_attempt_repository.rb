module Preparation
  module Infrastructure
    module Persistence
      class ActiveRecordDispatchAttemptRepository
        include Application::Ports::DispatchAttemptRepository

        def initialize(record_class: DispatchAttemptRecord, dispatch_class: DispatchRecord)
          @record_class = record_class
          @dispatch_class = dispatch_class
        end

        def start(dispatch_id:, outbox_event_id:, attempt_key:, system_invocation_id:, now:)
          record = nil
          record_class.transaction do
            dispatch_class.lock.find(dispatch_id)
            record = record_class.find_by(
              preparation_dispatch_id: dispatch_id,
              idempotency_key: attempt_key
            )
            unless record
              number = record_class.where(preparation_dispatch_id: dispatch_id)
                .maximum(:attempt_number).to_i + 1
              record = record_class.create!(
                preparation_dispatch_id: dispatch_id,
                outbox_event_id: outbox_event_id,
                attempt_number: number,
                status: "started",
                idempotency_key: attempt_key,
                actor_type: "system",
                actor_id: nil,
                system_invocation_id: system_invocation_id,
                started_at: now,
                created_at: now,
                updated_at: now
              )
            end
            ensure_identity!(record, outbox_event_id, system_invocation_id)
          end
          to_attempt(record)
        rescue ActiveRecord::RecordNotUnique, ActiveRecord::StaleObjectError => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def succeed(attempt_id:, now:)
          transition(attempt_id) do |record|
            if record.status == "started"
              record.update!(status: "succeeded", completed_at: now, updated_at: now)
            elsif record.status != "succeeded"
              raise Application::Ports::DispatchAttemptRepository::IntegrityFailure,
                "Preparation intake attempt has a conflicting terminal outcome"
            end
          end
        end

        def fail(attempt_id:, classification:, error_code:, failure_reference:, now:)
          transition(attempt_id) do |record|
            if record.status == "started"
              record.update!(
                status: "failed",
                completed_at: now,
                failure_classification: classification.to_s,
                error_code: error_code,
                failure_reference: failure_reference,
                updated_at: now
              )
            elsif record.status != "failed" ||
                record.failure_classification != classification.to_s ||
                record.error_code != error_code
              raise Application::Ports::DispatchAttemptRepository::IntegrityFailure,
                "Preparation intake attempt has a conflicting terminal outcome"
            end
          end
        end

        private

        attr_reader :record_class, :dispatch_class

        def transition(attempt_id)
          record = nil
          record_class.transaction do
            record = record_class.lock.find(attempt_id)
            yield record
          end
          to_attempt(record)
        rescue ActiveRecord::RecordNotFound, ActiveRecord::RecordInvalid,
          ActiveRecord::StatementInvalid => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def ensure_identity!(record, outbox_event_id, system_invocation_id)
          return if record.outbox_event_id.to_s == outbox_event_id.to_s &&
            record.system_invocation_id.to_s == system_invocation_id.to_s &&
            record.actor_type == "system"

          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure,
            "Preparation intake attempt identity conflicts with retained evidence"
        end

        def to_attempt(record)
          Application::Ports::DispatchAttemptRepository::Attempt.new(
            id: record.id.to_s,
            dispatch_id: record.preparation_dispatch_id.to_s,
            outbox_event_id: record.outbox_event_id&.to_s,
            attempt_number: record.attempt_number,
            attempt_key: record.idempotency_key,
            system_invocation_id: record.system_invocation_id&.to_s,
            status: record.status,
            started_at: record.started_at,
            completed_at: record.completed_at,
            failure_classification: record.failure_classification,
            error_code: record.error_code,
            failure_reference: record.failure_reference&.to_s
          ).freeze
        end
      end
    end
  end
end
