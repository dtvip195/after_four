require "time"

module Preparation
  module Infrastructure
    module Adapters
      class ActiveRecordDispatchRecoveryReader
        include Application::Ports::DispatchRecoveryReader

        READINESS_SQL = <<~SQL.freeze
          WITH readiness_sources AS (
            SELECT events.occurred_at AS sort_at,
                   'event'::text AS source_kind,
                   events.id AS source_id,
                   dispatches.id AS dispatch_id,
                   dispatches.order_id,
                   dispatches.branch_id,
                   dispatches.status AS dispatch_status,
                   dispatches.requested_at,
                   events.id AS outbox_event_id,
                   events.status AS outbox_status,
                   events.available_at
              FROM public.outbox_events AS events
              LEFT JOIN public.preparation_dispatches AS dispatches
                ON events.aggregate_type = 'PreparationDispatch'
               AND dispatches.id = events.aggregate_id
             WHERE events.event_type = 'preparation.dispatch_requested'
            UNION ALL
            SELECT dispatches.requested_at AS sort_at,
                   'dispatch'::text AS source_kind,
                   dispatches.id AS source_id,
                   dispatches.id AS dispatch_id,
                   dispatches.order_id,
                   dispatches.branch_id,
                   dispatches.status AS dispatch_status,
                   dispatches.requested_at,
                   NULL::uuid AS outbox_event_id,
                   NULL::varchar AS outbox_status,
                   NULL::timestamptz AS available_at
              FROM public.preparation_dispatches AS dispatches
             WHERE NOT EXISTS (
               SELECT 1
                 FROM public.outbox_events AS events
                WHERE events.event_type = 'preparation.dispatch_requested'
                  AND events.aggregate_type = 'PreparationDispatch'
                  AND events.aggregate_id = dispatches.id
             )
          )
          SELECT sources.*,
                 tickets.id AS ticket_id,
                 attempts.attempt_number,
                 attempts.status AS attempt_status,
                 attempts.started_at AS attempt_started_at,
                 attempts.completed_at AS attempt_completed_at,
                 attempts.failure_classification,
                 attempts.error_code,
                 attempts.failure_reference,
                 attempts.lease_owner,
                 attempts.lease_expires_at,
                 attempts.heartbeat_at,
                 quarantines.reason_code AS quarantine_reason,
                 quarantines.quarantined_at
            FROM readiness_sources AS sources
            LEFT JOIN public.preparation_tickets AS tickets
              ON tickets.preparation_dispatch_id = sources.dispatch_id
            LEFT JOIN LATERAL (
              SELECT retained.*
                FROM public.preparation_dispatch_attempts AS retained
               WHERE (sources.outbox_event_id IS NOT NULL
                      AND retained.outbox_event_id = sources.outbox_event_id)
                  OR (sources.outbox_event_id IS NULL
                      AND retained.preparation_dispatch_id = sources.dispatch_id)
               ORDER BY retained.attempt_number DESC
               LIMIT 1
            ) AS attempts ON TRUE
            LEFT JOIN public.preparation_dispatch_quarantines AS quarantines
              ON quarantines.outbox_event_id = sources.outbox_event_id
           WHERE sources.sort_at <= $1::timestamptz
             AND ($2::timestamptz IS NULL OR
                  (sources.sort_at, sources.source_kind, sources.source_id) >
                  ($2::timestamptz, $3::text, $4::uuid))
           ORDER BY sources.sort_at, sources.source_kind, sources.source_id
           LIMIT $5::integer
        SQL

        def initialize(connection_class: ApplicationRecord)
          @connection_class = connection_class
        end

        def list(limit:, cursor:, observed_at:)
          rows = raw_connection.exec_params(
            READINESS_SQL,
            [
              observed_at,
              cursor&.sort_at,
              cursor&.source_kind,
              cursor&.source_id,
              limit + 1
            ]
          ).to_a
          has_more = rows.length > limit
          rows = rows.first(limit)
          candidates = rows.map { |row| candidate_from(row) }.freeze
          Application::Ports::DispatchRecoveryReader::Page.new(
            candidates: candidates,
            next_cursor: has_more ? cursor_from(candidates.last, observed_at) : nil
          ).freeze
        rescue PG::Error, KeyError, ArgumentError => error
          raise ActiveRecord::StatementInvalid, error.message
        end

        private

        attr_reader :connection_class

        def raw_connection
          connection_class.connection.raw_connection
        end

        def candidate_from(row)
          Application::Contracts::DispatchRecoveryCandidate.new(
            cursor_sort_at: parse_time(row.fetch("sort_at")),
            cursor_source_kind: row.fetch("source_kind"),
            cursor_source_id: row.fetch("source_id"),
            dispatch_id: row["dispatch_id"],
            order_id: row["order_id"],
            branch_id: row["branch_id"],
            dispatch_status: row["dispatch_status"],
            requested_at: optional_time(row["requested_at"]) || parse_time(row.fetch("sort_at")),
            outbox_event_id: row["outbox_event_id"],
            outbox_status: row["outbox_status"],
            available_at: optional_time(row["available_at"]),
            ticket_id: row["ticket_id"],
            attempt_number: optional_integer(row["attempt_number"]),
            attempt_status: row["attempt_status"],
            attempt_started_at: optional_time(row["attempt_started_at"]),
            attempt_completed_at: optional_time(row["attempt_completed_at"]),
            failure_classification: row["failure_classification"],
            error_code: row["error_code"],
            failure_reference: row["failure_reference"],
            lease_owner: row["lease_owner"],
            lease_expires_at: optional_time(row["lease_expires_at"]),
            heartbeat_at: optional_time(row["heartbeat_at"]),
            quarantine_reason: row["quarantine_reason"],
            quarantined_at: optional_time(row["quarantined_at"])
          ).freeze
        end

        def cursor_from(candidate, observed_at)
          Application::Contracts::DispatchRecoveryCursor.new(
            observed_at: observed_at,
            sort_at: candidate.cursor_sort_at,
            source_kind: candidate.cursor_source_kind,
            source_id: candidate.cursor_source_id
          )
        end

        def parse_time(value)
          return value.to_time if value.respond_to?(:to_time)

          Time.iso8601(value)
        end

        def optional_time(value)
          value && parse_time(value)
        end

        def optional_integer(value)
          value && Integer(value)
        end
      end
    end
  end
end
