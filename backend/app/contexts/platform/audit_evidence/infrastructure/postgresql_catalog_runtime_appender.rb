require "time"

module Platform
  module AuditEvidence
    module Infrastructure
      class PostgresqlCatalogRuntimeAppender
        SQL = <<~SQL.freeze
          SELECT * FROM public.catalog_append_runtime_audit($1::uuid, $2::varchar)
        SQL

        def initialize(connection:, transaction:, capability:)
          @connection = connection
          @transaction = transaction
          @capability = capability
        end

        def append(context_id:, reason:)
          capability.verify!(connection:, transaction:)
          row = connection.raw_connection.exec_params(SQL, [ context_id, reason ]).first
          build_receipt(row)
        rescue PG::Error => error
          raise mapped_error(error), cause: error
        end

        private

        attr_reader :connection, :transaction, :capability

        def build_receipt(row)
          disposition = row&.fetch("disposition", nil)
          unless PostgresqlAppender::DISPOSITIONS.include?(disposition)
            raise Application::Errors::StorageUnavailable
          end
          recorded_at = row.fetch("recorded_at")
          recorded_at = recorded_at.is_a?(Time) ? recorded_at.utc : Time.parse(recorded_at).utc
          Application::Contracts::PendingAppendReceipt.new(
            event_id: row.fetch("event_id"),
            recorded_at:,
            registration_id: row.fetch("registration_id"),
            producer_key: row.fetch("producer_key"),
            event_type: row.fetch("event_type"),
            event_version: row.fetch("event_version").to_i,
            stable_attempt_key: row.fetch("stable_attempt_key"),
            disposition: disposition.to_sym
          )
        rescue KeyError, ArgumentError
          raise Application::Errors::StorageUnavailable
        end

        def mapped_error(error)
          case error.result&.error_field(PG::Result::PG_DIAG_SQLSTATE)
          when "AUE01"
            Application::Errors::EventNotApproved.new
          when "AUE02", "42501"
            Application::Errors::SecurityControlFailure.new
          when "23505"
            Application::Errors::ConflictingReplay.new
          else
            Application::Errors::StorageUnavailable.new
          end
        end
      end
    end
  end
end
