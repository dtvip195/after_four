module Platform
  module AuditEvidence
    module Infrastructure
      class PostgresqlCatalogAppendReceiptReader
        include Application::Ports::AppendReceiptReader

        SQL = <<~SQL.freeze
          SELECT * FROM public.audit_evidence_find_catalog_append_receipt(
            $1::uuid, $2::uuid, $3::varchar, $4::uuid, $5::varchar, $6::varchar
          )
        SQL

        def initialize(connection:)
          @connection = connection
        end

        def find(lookup)
          row = connection.raw_connection.exec_params(
            SQL,
            [
              lookup.organization_id, lookup.actor_id, lookup.target_type, lookup.target_id,
              lookup.operation, lookup.stable_attempt_key
            ]
          ).first
          return unless row

          Application::Contracts::PendingAppendReceipt.new(
            event_id: row.fetch("event_id"),
            recorded_at: time(row.fetch("recorded_at")),
            registration_id: row.fetch("registration_id"),
            producer_key: row.fetch("producer_key"),
            event_type: row.fetch("event_type"),
            event_version: row.fetch("event_version").to_i,
            stable_attempt_key: row.fetch("stable_attempt_key"),
            disposition: :matched_existing_in_current_snapshot
          )
        rescue PG::Error, KeyError, ArgumentError
          raise Application::Ports::AppendReceiptReader::Unavailable
        end

        private

        attr_reader :connection

        def time(value)
          value.is_a?(Time) ? value.utc : Time.iso8601(value).utc
        end
      end
    end
  end
end
