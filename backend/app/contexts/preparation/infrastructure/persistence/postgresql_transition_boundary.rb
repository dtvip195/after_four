require "json"
require "time"

module Preparation
  module Infrastructure
    module Persistence
      class PostgresqlTransitionBoundary
        include Application::Ports::TransitionBoundary

        OPEN_INTAKE_SQL = <<~SQL.freeze
          SELECT public.preparation_open_intake_transition(
            $1::uuid, $2::uuid, $3::uuid, $4::uuid
          ) AS context_id
        SQL
        BIND_INTAKE_SQL = <<~SQL.freeze
          SELECT public.preparation_bind_intake_snapshot($1::uuid, $2::varchar)
        SQL
        COMPLETE_INTAKE_SQL = <<~SQL.freeze
          SELECT public.preparation_complete_intake_transition($1::uuid, $2::uuid)
        SQL
        OPEN_EXECUTION_SQL = <<~SQL.freeze
          SELECT public.preparation_open_execution_transition(
            $1::varchar, $2::varchar, $3::uuid, $4::uuid, $5::uuid, $6::uuid,
            $7::uuid, $8::uuid, $9::uuid, $10::varchar, $11::varchar, $12::uuid,
            $13::uuid, $14::uuid, $15::timestamptz, $16::varchar, $17::varchar,
            $18::jsonb
          ) AS context_id
        SQL
        COMPLETE_EXECUTION_SQL = <<~SQL.freeze
          SELECT public.preparation_complete_execution_transition($1::uuid, $2::uuid)
        SQL

        def open_intake(connection:, attempt:, lease_token:, outbox_event_id:)
          return unless guarded_runtime?(connection)

          connection.raw_connection.exec_params(
            OPEN_INTAKE_SQL,
            [ outbox_event_id, attempt.id, lease_token, attempt.system_invocation_id ]
          ).first.fetch("context_id")
        rescue PG::Error, KeyError
          raise Application::Ports::TransitionBoundary::RuntimeSecurityControlFailure
        end

        def bind_intake_snapshot(connection:, context_id:, source_snapshot_fingerprint:)
          return unless context_id

          connection.raw_connection.exec_params(
            BIND_INTAKE_SQL,
            [ context_id, source_snapshot_fingerprint ]
          )
        rescue PG::Error
          raise Application::Ports::TransitionBoundary::RuntimeSecurityControlFailure
        end

        def complete_intake(connection:, context_id:, audit_receipt:)
          return unless context_id

          connection.raw_connection.exec_params(
            COMPLETE_INTAKE_SQL,
            [ context_id, audit_receipt&.event_id ]
          )
        rescue PG::Error
          raise Application::Ports::TransitionBoundary::RuntimeSecurityControlFailure
        end

        def open_execution(
          connection:, authorization:, operation:, ticket_id:, item_id:, idempotency_key:,
          request_fingerprint:, before_state:, session_secret:
        )
          return unless guarded_runtime?(connection)
          unless Application::Contracts::CommandAuthorization.trusted?(authorization, operation: operation)
            raise Application::Ports::TransitionBoundary::RuntimeSecurityControlFailure
          end
          unless session_secret.instance_of?(String) && !session_secret.empty?
            raise Application::Ports::TransitionBoundary::RuntimeSecurityControlFailure
          end

          connection.raw_connection.exec_params(
            OPEN_EXECUTION_SQL,
            [
              operation.to_s, session_secret, authorization.organization_id,
              authorization.branch_id, ticket_id, item_id, authorization.actor_id,
              authorization.session_id, authorization.correlation_id,
              authorization.capability, authorization.authority_kind.to_s,
              authorization.role_assignment_reference, authorization.employee_reference,
              authorization.assurance_reference, authorization.authorized_at.iso8601(6),
              idempotency_key, request_fingerprint, JSON.generate(before_state)
            ]
          ).first.fetch("context_id")
        rescue PG::Error, KeyError
          raise Application::Ports::TransitionBoundary::RuntimeSecurityControlFailure
        end

        def complete_execution(connection:, context_id:, audit_receipt:)
          return unless context_id

          connection.raw_connection.exec_params(
            COMPLETE_EXECUTION_SQL,
            [ context_id, audit_receipt.event_id ]
          )
        rescue PG::Error
          raise Application::Ports::TransitionBoundary::RuntimeSecurityControlFailure
        end

        private

        def guarded_runtime?(connection)
          value = connection.select_value(<<~SQL)
            SELECT NOT (
              session_user = pg_get_userbyid(tables.relowner)
              OR pg_has_role(session_user, pg_get_userbyid(tables.relowner), 'MEMBER')
            )
            FROM pg_class AS tables
            WHERE tables.oid = 'public.preparation_tickets'::regclass
          SQL
          ActiveModel::Type::Boolean.new.cast(value)
        end
      end
    end
  end
end
