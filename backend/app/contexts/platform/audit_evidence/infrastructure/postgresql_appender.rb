require "json"
require "time"

module Platform
  module AuditEvidence
    module Infrastructure
      class PostgresqlAppender
        include Application::Ports::Appender

        SQL = <<~SQL.freeze
          SELECT * FROM public.audit_evidence_append_organization_event(
            $1::uuid, $2::uuid, $3::uuid, $4::varchar, $5::varchar, $6::varchar,
            $7::varchar, $8::smallint, $9::timestamptz, $10::uuid, $11::uuid,
            $12::uuid, $13::uuid, $14::varchar, $15::uuid, $16::varchar, $17::jsonb
          )
        SQL
        SYSTEM_SQL = <<~SQL.freeze
          SELECT * FROM public.audit_evidence_append_system_organization_event(
            $1::uuid, $2::uuid, $3::uuid, $4::varchar, $5::varchar, $6::varchar,
            $7::varchar, $8::smallint, $9::timestamptz, $10::varchar, $11::smallint,
            $12::uuid, $13::uuid, $14::uuid, $15::varchar, $16::uuid, $17::varchar,
            $18::jsonb
          )
        SQL
        DISPOSITIONS = %w[inserted_in_current_transaction matched_existing_in_current_snapshot].freeze

        def initialize(connection:, transaction:, capability:)
          @connection = connection
          @transaction = transaction
          @capability = capability
        end

        def append(event_id:, registration:, request:)
          capability.verify!(connection: connection, transaction: transaction)
          sql, values = append_call(event_id:, registration:, request:)
          row = connection.raw_connection.exec_params(sql, values).first
          build_receipt(row:, registration:, request:)
        rescue PG::Error => error
          raise mapped_error(error), cause: error
        end

        private

        attr_reader :connection, :transaction, :capability

        def append_call(event_id:, registration:, request:)
          if request.actor_evidence.is_a?(Domain::SystemActorEvidence)
            [ SYSTEM_SQL, system_parameters(event_id:, registration:, request:) ]
          else
            [ SQL, human_parameters(event_id:, registration:, request:) ]
          end
        end

        def human_parameters(event_id:, registration:, request:)
          draft = request.event_draft
          actor = request.actor_evidence
          [
            event_id,
            request.organization_reference.to_s,
            registration.registration_id.to_s,
            registration.failure_class,
            registration.producer_key,
            draft.stable_attempt_key,
            registration.event_type,
            registration.event_version,
            draft.occurred_at.iso8601(6),
            actor.user_id.to_s,
            actor.session_id&.to_s,
            draft.correlation_id&.to_s,
            draft.causation_id&.to_s,
            draft.target_type,
            draft.target_id&.to_s,
            draft.outcome,
            JSON.generate(draft.metadata)
          ]
        end

        def system_parameters(event_id:, registration:, request:)
          draft = request.event_draft
          actor = request.actor_evidence
          [
            event_id,
            request.organization_reference.to_s,
            registration.registration_id.to_s,
            registration.failure_class,
            registration.producer_key,
            draft.stable_attempt_key,
            registration.event_type,
            registration.event_version,
            draft.occurred_at.iso8601(6),
            actor.producer_key,
            actor.producer_version,
            actor.invocation_id.to_s,
            draft.correlation_id&.to_s,
            draft.causation_id&.to_s,
            draft.target_type,
            draft.target_id&.to_s,
            draft.outcome,
            JSON.generate(draft.metadata)
          ]
        end

        def build_receipt(row:, registration:, request:)
          disposition = row&.fetch("disposition", nil)
          raise Application::Errors::StorageUnavailable unless DISPOSITIONS.include?(disposition)
          recorded_at = row.fetch("recorded_at")
          recorded_at = recorded_at.is_a?(Time) ? recorded_at.utc : Time.parse(recorded_at).utc

          Application::Contracts::PendingAppendReceipt.new(
            event_id: row.fetch("event_id"),
            recorded_at: recorded_at,
            registration_id: registration.registration_id.to_s,
            producer_key: registration.producer_key,
            event_type: registration.event_type,
            event_version: registration.event_version,
            stable_attempt_key: request.event_draft.stable_attempt_key,
            disposition: disposition.to_sym
          )
        rescue KeyError, ArgumentError
          raise Application::Errors::StorageUnavailable
        end

        def mapped_error(error)
          case sqlstate(error)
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

        def sqlstate(error)
          error.result&.error_field(PG::Result::PG_DIAG_SQLSTATE)
        end
      end
    end
  end
end
