require "time"

module Orders
  module Infrastructure
    module Persistence
      class PostgresqlCancellationTransitionBoundary
        OPEN_SQL = <<~SQL.freeze
          SELECT public.order_open_cancellation_transition(
            $1::varchar, $2::varchar, $3::uuid, $4::uuid, $5::uuid, $6::uuid,
            $7::uuid, $8::uuid, $9::varchar, $10::varchar, $11::uuid, $12::uuid,
            $13::uuid, $14::timestamptz, $15::varchar, $16::varchar, $17::uuid
          ) AS context_id
        SQL
        COMPLETE_SQL = <<~SQL.freeze
          SELECT public.order_complete_cancellation_transition($1::uuid)
        SQL

        def open(
          authorization:, order_id:, case_id:, reason:, idempotency_key:, session_secret:
        )
          connection = ActiveRecord::Base.connection
          return unless guarded_runtime?(connection)
          unless Application::Contracts::OperationalAuthorization.trusted?(authorization)
            raise Application::Ports::CancellationTransitionBoundary::RuntimeSecurityControlFailure
          end
          unless session_secret.instance_of?(String) && !session_secret.empty?
            raise Application::Ports::CancellationTransitionBoundary::RuntimeSecurityControlFailure
          end

          connection.raw_connection.exec_params(
            OPEN_SQL,
            [
              authorization.operation.to_s, session_secret, authorization.brand_id,
              authorization.branch_id, order_id, authorization.actor_id,
              authorization.session_id, authorization.correlation_id,
              authorization.capability, authorization.authority_kind.to_s,
              authorization.membership_reference, authorization.employee_reference,
              authorization.assurance_reference, authorization.authorized_at.iso8601(6),
              reason, idempotency_key, case_id
            ]
          ).first.fetch("context_id")
        rescue PG::Error, KeyError
          raise Application::Ports::CancellationTransitionBoundary::RuntimeSecurityControlFailure
        end

        def complete(context_id:)
          return unless context_id

          ActiveRecord::Base.connection.raw_connection.exec_params(COMPLETE_SQL, [ context_id ])
        rescue PG::Error
          raise Application::Ports::CancellationTransitionBoundary::RuntimeSecurityControlFailure
        end

        private

        def guarded_runtime?(connection)
          value = connection.select_value(<<~SQL)
            SELECT NOT (
              session_user = pg_get_userbyid(tables.relowner)
              OR pg_has_role(session_user, pg_get_userbyid(tables.relowner), 'MEMBER')
            )
            FROM pg_class AS tables
            WHERE tables.oid = 'public.orders'::regclass
          SQL
          ActiveModel::Type::Boolean.new.cast(value)
        end
      end
    end
  end
end
