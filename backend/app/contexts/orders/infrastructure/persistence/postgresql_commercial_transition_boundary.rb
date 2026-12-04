require "time"

module Orders
  module Infrastructure
    module Persistence
      class PostgresqlCommercialTransitionBoundary
        OPEN_SQL = <<~SQL.freeze
          SELECT public.order_open_commercial_transition(
            $1::varchar, $2::varchar, $3::uuid, $4::uuid, $5::uuid, $6::uuid,
            $7::uuid, $8::uuid, $9::uuid, $10::varchar, $11::varchar, $12::uuid,
            $13::uuid, $14::uuid, $15::timestamptz, $16::varchar, $17::varchar
          ) AS context_id
        SQL
        EVIDENCE_SQL = <<~SQL.freeze
          SELECT * FROM public.order_commercial_transition_evidence($1::uuid)
        SQL
        COMPLETE_SQL = <<~SQL.freeze
          SELECT public.order_complete_commercial_transition($1::uuid, $2::uuid)
        SQL

        def open(
          connection:, authorization:, operation:, order_id:, item_id:, idempotency_key:,
          request_fingerprint:, session_secret:
        )
          return unless guarded_runtime?(connection)
          unless Application::Contracts::CommandAuthorization.trusted?(authorization, operation: operation)
            raise Application::Ports::CommercialTransitionBoundary::RuntimeSecurityControlFailure
          end
          unless session_secret.instance_of?(String) && !session_secret.empty?
            raise Application::Ports::CommercialTransitionBoundary::RuntimeSecurityControlFailure
          end

          connection.raw_connection.exec_params(
            OPEN_SQL,
            [
              operation.to_s, session_secret, authorization.organization_id,
              authorization.branch_id, order_id, item_id, authorization.actor_id,
              authorization.session_id, authorization.correlation_id,
              authorization.capability, authorization.authority_kind.to_s,
              authorization.role_assignment_reference, authorization.employee_reference,
              authorization.assurance_reference, authorization.authorized_at.iso8601(6),
              idempotency_key, request_fingerprint
            ]
          ).first.fetch("context_id")
        rescue PG::Error, KeyError
          raise Application::Ports::CommercialTransitionBoundary::RuntimeSecurityControlFailure
        end

        def evidence(connection:, context_id:)
          return [] unless context_id

          connection.raw_connection.exec_params(EVIDENCE_SQL, [ context_id ]).map do |row|
            Application::Ports::RepricingAcceptanceRepository::Acceptance.new(
              id: row.fetch("transition_id"),
              transition_id: row.fetch("transition_id"),
              branch_id: row.fetch("branch_id"),
              order_id: row.fetch("order_id"),
              order_item_id: row.fetch("order_item_id"),
              operation_type: row.fetch("operation_type"),
              idempotency_key: row.fetch("idempotency_key"),
              acceptance_sequence: Integer(row.fetch("acceptance_sequence")),
              before_price_version_id: row.fetch("before_price_version_id"),
              after_price_version_id: row.fetch("after_price_version_id"),
              before_evidence_fingerprint: row.fetch("before_evidence_fingerprint"),
              after_evidence_fingerprint: row.fetch("after_evidence_fingerprint"),
              before_unit_price_amount: Integer(row.fetch("before_unit_price_amount")),
              after_unit_price_amount: Integer(row.fetch("after_unit_price_amount")),
              before_publication_decision_reference: row.fetch("before_publication_decision_reference"),
              after_publication_decision_reference: row.fetch("after_publication_decision_reference"),
              currency_code: row.fetch("currency_code"),
              quantity: Integer(row.fetch("after_quantity")),
              before_quantity: Integer(row.fetch("before_quantity")),
              after_quantity: Integer(row.fetch("after_quantity")),
              actor_id: row.fetch("actor_id"),
              accepted_at: Time.iso8601(row.fetch("accepted_at")),
              correlation_id: row.fetch("correlation_id")
            )
          end
        rescue PG::Error, KeyError, ArgumentError
          raise Application::Ports::CommercialTransitionBoundary::RuntimeSecurityControlFailure
        end

        def complete(connection:, context_id:, audit_receipt:)
          return unless context_id

          connection.raw_connection.exec_params(
            COMPLETE_SQL,
            [ context_id, audit_receipt.event_id ]
          )
        rescue PG::Error
          raise Application::Ports::CommercialTransitionBoundary::RuntimeSecurityControlFailure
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
