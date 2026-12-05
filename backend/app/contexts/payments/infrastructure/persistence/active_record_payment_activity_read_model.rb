require "time"

module Payments
  module Infrastructure
    module Persistence
      class ActiveRecordPaymentActivityReadModel
        include Application::Ports::PaymentActivityReadModel

        LIST_SQL = "SELECT * FROM public.payment_list_activity(" \
          "$1::varchar, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6::uuid, " \
          "$7::varchar, $8::varchar, $9::uuid, $10::uuid, $11::uuid, $12::timestamptz, " \
          "$13::uuid, $14::timestamptz, $15::varchar, $16::uuid, $17::integer)".freeze

        def list(order_id:, cursor:, limit:, authorization:, session_secret:)
          rows = PaymentRecord.connection.raw_connection.exec_params(
            LIST_SQL,
            authority_parameters(session_secret, authorization) + [
              order_id,
              cursor&.occurred_at&.iso8601(6),
              cursor&.activity_type,
              cursor&.id,
              limit
            ]
          )
          rows.map { |row| fact(row) }
        rescue PG::Error => error
          message = error.result&.error_field(PG::Result::PG_DIAG_MESSAGE_PRIMARY)
          code, public_message = if message == "Payment activity scope is invalid"
            [ "resource_not_found", "Order payment activity was not found" ]
          else
            [ "forbidden", "Payment activity review was rejected by database authority" ]
          end
          raise Domain::Errors::RuleViolation.new(code, public_message), cause: error
        end

        private

        def authority_parameters(session_secret, authorization)
          [
            session_secret, authorization.actor_id, authorization.organization_id,
            authorization.branch_id, authorization.session_id, authorization.correlation_id,
            authorization.capability, authorization.authority_kind.to_s,
            authorization.role_assignment_reference, authorization.employee_reference,
            authorization.assurance_reference, authorization.authorized_at.iso8601(6)
          ]
        end

        def fact(row)
          Application::Ports::PaymentActivityReadModel::Fact.new(
            id: row.fetch("activity_id"),
            activity_type: row.fetch("activity_type"),
            occurred_at: parse_time(row.fetch("occurred_at")),
            status: row.fetch("status"),
            method: row["method"],
            amount: row["amount"] && Integer(row.fetch("amount")),
            currency_code: row["currency_code"],
            actor_id: row["actor_id"],
            related_id: row["related_id"],
            failure_code: row["failure_code"]
          )
        end

        def parse_time(value)
          value.respond_to?(:to_time) ? value.to_time.utc : Time.iso8601(value)
        end
      end
    end
  end
end
