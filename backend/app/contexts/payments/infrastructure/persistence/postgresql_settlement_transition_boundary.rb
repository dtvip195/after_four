require "time"

module Payments
  module Infrastructure
    module Persistence
      class PostgresqlSettlementTransitionBoundary
        include Application::Ports::SettlementTransitionBoundary

        OPEN_SQL = <<~SQL.freeze
          SELECT * FROM public.payment_open_settlement_transition(
            $1::varchar, $2::uuid, $3::uuid, $4::bigint, $5::varchar, $6::varchar,
            $7::uuid, $8::uuid, $9::uuid, $10::uuid, $11::uuid, $12::varchar,
            $13::varchar, $14::uuid, $15::uuid, $16::uuid, $17::uuid, $18::timestamptz,
            $19::varchar, $20::uuid
          )
        SQL
        COMPLETE_SQL = <<~SQL.freeze
          SELECT public.payment_complete_settlement_transition($1::uuid, $2::uuid, $3::uuid)
        SQL

        def open(
          transaction:, authorization:, method:, order_id:, payment_id:, attempt_id:, amount:,
          currency_code:, idempotency_key:, session_secret:, settlement_reference: nil
        )
          connection = transaction.connection
          return Application::Ports::SettlementTransitionBoundary::Context.new(
            id: nil, decided_at: nil, replayed: false
          ) unless guarded_runtime?(connection)
          unless Application::Contracts::SettlementAuthorization.trusted?(authorization) &&
              authorization.payment_method == method &&
              session_secret.instance_of?(String) && !session_secret.empty?
            raise Application::Ports::SettlementTransitionBoundary::RuntimeSecurityControlFailure
          end

          row = connection.raw_connection.exec_params(
            OPEN_SQL,
            [
              session_secret, order_id, payment_id, amount, currency_code, idempotency_key,
              attempt_id, authorization.actor_id, authorization.organization_id,
              authorization.branch_id, authorization.session_id, authorization.capability,
              authorization.authority_kind.to_s, authorization.role_assignment_reference,
              authorization.employee_reference, authorization.assurance_reference,
              authorization.correlation_id, authorization.authorized_at.iso8601(6),
              method, settlement_reference
            ]
          ).first
          Application::Ports::SettlementTransitionBoundary::Context.new(
            id: row.fetch("context_id"),
            decided_at: parse_time(row.fetch("decided_at")),
            replayed: ActiveModel::Type::Boolean.new.cast(row.fetch("replayed"))
          )
        rescue PG::Error => error
          conflict = business_conflict(error)
          raise conflict if conflict

          raise Application::Ports::SettlementTransitionBoundary::RuntimeSecurityControlFailure
        rescue KeyError, ArgumentError
          raise Application::Ports::SettlementTransitionBoundary::RuntimeSecurityControlFailure
        end

        def complete(
          transaction:, context_id:, audit_event_id:, organization_audit_event_id: nil
        )
          return unless context_id

          transaction.connection.raw_connection.exec_params(
            COMPLETE_SQL, [ context_id, audit_event_id, organization_audit_event_id ]
          )
        rescue PG::Error => error
          raise Application::Ports::SettlementTransitionBoundary::RuntimeSecurityControlFailure
        end

        private

        def parse_time(value)
          value.respond_to?(:to_time) ? value.to_time.utc : Time.iso8601(value)
        end

        def guarded_runtime?(connection)
          value = connection.select_value(<<~SQL)
            SELECT NOT (
              session_user = pg_get_userbyid(tables.relowner)
              OR pg_has_role(session_user, pg_get_userbyid(tables.relowner), 'MEMBER')
            )
            FROM pg_class AS tables
            WHERE tables.oid = 'public.payments'::regclass
          SQL
          ActiveModel::Type::Boolean.new.cast(value)
        end

        def business_conflict(error)
          message = error.result&.error_field(PG::Result::PG_DIAG_MESSAGE_PRIMARY)
          case message
          when "Settlement idempotency key conflicts with prior evidence"
            Application::Ports::SettlementTransitionBoundary::BusinessConflict.new(
              "idempotency_conflict", "Idempotency key was already used with different input"
            )
          when "Payment is already settled"
            Application::Ports::SettlementTransitionBoundary::BusinessConflict.new(
              "payment_already_fully_settled", "Payment is already settled"
            )
          when "Payment result is unresolved"
            Application::Ports::SettlementTransitionBoundary::BusinessConflict.new(
              "payment_result_unknown", "A payment attempt still requires resolution"
            )
          end
        end
      end
    end
  end
end
