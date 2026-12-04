require "time"

module Preparation
  module Infrastructure
    module Persistence
      class ActiveRecordDispatchAttemptRepository
        include Application::Ports::DispatchAttemptRepository

        LIST_DUE_SQL = <<~SQL.freeze
          SELECT events.id AS outbox_event_id,
                 events.event_type,
                 events.aggregate_type,
                 events.aggregate_id AS dispatch_id,
                 events.status AS outbox_status,
                 events.available_at,
                 (SELECT count(*) FROM public.preparation_dispatch_attempts AS counted
                   WHERE counted.outbox_event_id = events.id) AS attempt_count,
                 latest.id AS attempt_id,
                 latest.preparation_dispatch_id,
                 latest.outbox_event_id AS attempt_outbox_event_id,
                 latest.attempt_number,
                 latest.idempotency_key,
                 latest.system_invocation_id,
                 latest.status AS attempt_status,
                 latest.started_at,
                 latest.completed_at,
                 latest.failure_classification,
                 latest.error_code,
                 latest.failure_reference,
                 latest.lease_token,
                 latest.lease_owner,
                 latest.lease_expires_at,
                 latest.heartbeat_at,
                 (quarantine.id IS NOT NULL) AS quarantined
            FROM public.outbox_events AS events
            LEFT JOIN LATERAL (
              SELECT attempts.*
                FROM public.preparation_dispatch_attempts AS attempts
               WHERE attempts.outbox_event_id = events.id
               ORDER BY attempts.attempt_number DESC
               LIMIT 1
            ) AS latest ON TRUE
            LEFT JOIN public.preparation_dispatch_quarantines AS quarantine
              ON quarantine.outbox_event_id = events.id
           WHERE events.event_type = 'preparation.dispatch_requested'
             AND events.status = 'pending'
             AND events.available_at <= $1::timestamptz
           ORDER BY events.available_at, events.id
           LIMIT $2::integer
        SQL
        CLAIM_SQL = <<~SQL.freeze
          SELECT public.preparation_claim_dispatch_delivery(
            $1::uuid, $2::uuid, $3::uuid, $4::varchar, $5::timestamptz,
            $6::integer, $7::timestamptz
          ) AS attempt_id
        SQL
        HEARTBEAT_SQL = <<~SQL.freeze
          SELECT public.preparation_heartbeat_dispatch_delivery(
            $1::uuid, $2::uuid, $3::timestamptz, $4::timestamptz
          )
        SQL
        SUCCEED_SQL = <<~SQL.freeze
          SELECT public.preparation_succeed_dispatch_delivery(
            $1::uuid, $2::uuid, $3::timestamptz
          )
        SQL
        FAIL_SQL = <<~SQL.freeze
          SELECT public.preparation_fail_dispatch_delivery(
            $1::uuid, $2::uuid, $3::varchar, $4::varchar, $5::uuid,
            $6::timestamptz, $7::timestamptz
          )
        SQL
        QUARANTINE_SQL = <<~SQL.freeze
          SELECT public.preparation_quarantine_dispatch_event(
            $1::uuid, $2::varchar, $3::uuid, $4::uuid, $5::timestamptz
          )
        SQL

        def initialize(record_class: DispatchAttemptRecord, connection_class: ApplicationRecord)
          @record_class = record_class
          @connection_class = connection_class
        end

        def list_due(limit:, now:)
          raw_connection.exec_params(LIST_DUE_SQL, [ now, limit ]).map do |row|
            Application::Ports::DispatchAttemptRepository::Candidate.new(
              outbox_event_id: row.fetch("outbox_event_id"),
              event_type: row.fetch("event_type"),
              aggregate_type: row.fetch("aggregate_type"),
              dispatch_id: row.fetch("dispatch_id"),
              outbox_status: row.fetch("outbox_status"),
              available_at: convert_time(row.fetch("available_at")),
              attempt_count: Integer(row.fetch("attempt_count")),
              latest_attempt: row["attempt_id"] && attempt_from_row(row),
              quarantined: ActiveModel::Type::Boolean.new.cast(row.fetch("quarantined"))
            ).freeze
          end.freeze
        rescue PG::Error, KeyError, ArgumentError => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def claim(
          outbox_event_id:, system_invocation_id:, lease_token:, lease_owner:,
          lease_expires_at:, maximum_attempts:, now:
        )
          row = raw_connection.exec_params(
            CLAIM_SQL,
            [
              outbox_event_id, system_invocation_id, lease_token, lease_owner,
              lease_expires_at, maximum_attempts, now
            ]
          ).first
          attempt_id = row&.fetch("attempt_id")
          return if attempt_id.nil?

          to_attempt(record_class.find(attempt_id))
        rescue PG::RaiseException => error
          code = error.result.error_field(PG::Result::PG_DIAG_MESSAGE_PRIMARY)
          if code&.start_with?("preparation_dispatch_candidate_")
            raise Application::Ports::DispatchAttemptRepository::InvalidCandidate,
              code.delete_prefix("preparation_dispatch_candidate_")
          end
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        rescue PG::Error, ActiveRecord::ActiveRecordError, KeyError => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def active(attempt_id:, lease_token:, now:)
          record = record_class.find(attempt_id)
          unless record.status == "started" && record.lease_token.to_s == lease_token.to_s &&
              record.lease_expires_at && record.lease_expires_at > now
            raise Application::Ports::DispatchAttemptRepository::IntegrityFailure,
              "Preparation dispatch lease is not active"
          end

          to_attempt(record)
        rescue ActiveRecord::RecordNotFound => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def heartbeat(attempt_id:, lease_token:, lease_expires_at:, now:)
          raw_connection.exec_params(
            HEARTBEAT_SQL,
            [ attempt_id, lease_token, lease_expires_at, now ]
          )
          active(attempt_id: attempt_id, lease_token: lease_token, now: now)
        rescue PG::Error => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def succeed(attempt_id:, lease_token:, now:)
          raw_connection.exec_params(SUCCEED_SQL, [ attempt_id, lease_token, now ])
          to_attempt(record_class.find(attempt_id))
        rescue PG::Error, ActiveRecord::RecordNotFound => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def fail(
          attempt_id:, lease_token:, classification:, error_code:, failure_reference:,
          retry_at:, now:
        )
          raw_connection.exec_params(
            FAIL_SQL,
            [
              attempt_id, lease_token, classification, error_code, failure_reference,
              retry_at, now
            ]
          )
          to_attempt(record_class.find(attempt_id))
        rescue PG::Error, ActiveRecord::RecordNotFound => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def quarantine(
          outbox_event_id:, reason_code:, failure_reference:, system_invocation_id:, now:
        )
          raw_connection.exec_params(
            QUARANTINE_SQL,
            [ outbox_event_id, reason_code, failure_reference, system_invocation_id, now ]
          )
          true
        rescue PG::Error => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        private

        attr_reader :record_class, :connection_class

        def raw_connection
          connection_class.connection.raw_connection
        end

        def attempt_from_row(row)
          Application::Ports::DispatchAttemptRepository::Attempt.new(
            id: row.fetch("attempt_id"),
            dispatch_id: row.fetch("preparation_dispatch_id"),
            outbox_event_id: row.fetch("attempt_outbox_event_id"),
            attempt_number: Integer(row.fetch("attempt_number")),
            attempt_key: row.fetch("idempotency_key"),
            system_invocation_id: row.fetch("system_invocation_id"),
            status: row.fetch("attempt_status"),
            started_at: convert_time(row.fetch("started_at")),
            completed_at: optional_time(row["completed_at"]),
            failure_classification: row["failure_classification"],
            error_code: row["error_code"],
            failure_reference: row["failure_reference"],
            lease_token: row["lease_token"],
            lease_owner: row["lease_owner"],
            lease_expires_at: optional_time(row["lease_expires_at"]),
            heartbeat_at: optional_time(row["heartbeat_at"])
          ).freeze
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
            failure_reference: record.failure_reference&.to_s,
            lease_token: record.lease_token&.to_s,
            lease_owner: record.lease_owner,
            lease_expires_at: record.lease_expires_at,
            heartbeat_at: record.heartbeat_at
          ).freeze
        end

        def optional_time(value)
          value && convert_time(value)
        end

        def convert_time(value)
          return value.to_time if value.respond_to?(:to_time)

          Time.iso8601(value)
        end
      end
    end
  end
end
