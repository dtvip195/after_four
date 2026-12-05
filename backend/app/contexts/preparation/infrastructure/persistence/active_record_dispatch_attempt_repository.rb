require "time"

module Preparation
  module Infrastructure
    module Persistence
      class ActiveRecordDispatchAttemptRepository
        include Application::Ports::DispatchAttemptRepository

        LIST_DUE_SQL = <<~SQL.freeze
          SELECT * FROM public.preparation_list_dispatch_candidates(
            $1::timestamptz, $2::integer
          )
        SQL
        CLAIM_SQL = <<~SQL.freeze
          SELECT public.preparation_claim_dispatch_delivery(
            $1::uuid, $2::uuid, $3::uuid, $4::varchar
          ) AS attempt_id
        SQL
        ATTEMPT_SQL = <<~SQL.freeze
          SELECT * FROM public.preparation_dispatch_attempt_snapshot($1::uuid, $2::uuid)
        SQL
        HEARTBEAT_SQL = <<~SQL.freeze
          SELECT public.preparation_heartbeat_dispatch_delivery(
            $1::uuid, $2::uuid
          )
        SQL
        SUCCEED_SQL = <<~SQL.freeze
          SELECT public.preparation_succeed_dispatch_delivery(
            $1::uuid, $2::uuid
          )
        SQL
        FAIL_SQL = <<~SQL.freeze
          SELECT public.preparation_fail_dispatch_delivery(
            $1::uuid, $2::uuid, $3::varchar, $4::varchar, $5::uuid, $6::varchar
          )
        SQL
        QUARANTINE_SQL = <<~SQL.freeze
          SELECT public.preparation_quarantine_dispatch_event(
            $1::uuid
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
          outbox_event_id:, system_invocation_id:, lease_token:, lease_owner:
        )
          row = raw_connection.exec_params(
            CLAIM_SQL,
            [
              outbox_event_id, system_invocation_id, lease_token, lease_owner
            ]
          ).first
          attempt_id = row&.fetch("attempt_id")
          return if attempt_id.nil?

          active(attempt_id: attempt_id, lease_token: lease_token, now: nil)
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
          row = raw_connection.exec_params(ATTEMPT_SQL, [ attempt_id, lease_token ]).first
          raise KeyError, "Preparation dispatch lease is not active" unless row

          attempt_from_row(row)
        rescue PG::Error, KeyError => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def heartbeat(attempt_id:, lease_token:)
          raw_connection.exec_params(HEARTBEAT_SQL, [ attempt_id, lease_token ])
          active(attempt_id: attempt_id, lease_token: lease_token, now: nil)
        rescue PG::Error => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def succeed(attempt_id:, lease_token:)
          raw_connection.exec_params(SUCCEED_SQL, [ attempt_id, lease_token ])
          true
        rescue PG::Error, ActiveRecord::RecordNotFound => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def fail(
          attempt_id:, lease_token:, classification:, error_code:, failure_reference:,
          source_snapshot_fingerprint: nil
        )
          raw_connection.exec_params(
            FAIL_SQL,
            [
              attempt_id, lease_token, classification, error_code, failure_reference,
              source_snapshot_fingerprint
            ]
          )
          true
        rescue PG::Error, ActiveRecord::RecordNotFound => error
          raise Application::Ports::DispatchAttemptRepository::IntegrityFailure, error.message
        end

        def quarantine(outbox_event_id:)
          raw_connection.exec_params(QUARANTINE_SQL, [ outbox_event_id ])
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
            outbox_event_id: row["attempt_outbox_event_id"] || row.fetch("outbox_event_id"),
            attempt_number: Integer(row.fetch("attempt_number")),
            attempt_key: row.fetch("idempotency_key"),
            system_invocation_id: row.fetch("system_invocation_id"),
            status: row.fetch("attempt_status"),
            started_at: convert_time(row.fetch("started_at")),
            completed_at: optional_time(row["completed_at"]),
            failure_classification: row["failure_classification"],
            error_code: row["error_code"],
            failure_reference: row["failure_reference"],
            lease_expires_at: optional_time(row["lease_expires_at"]),
            heartbeat_at: optional_time(row["heartbeat_at"])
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
