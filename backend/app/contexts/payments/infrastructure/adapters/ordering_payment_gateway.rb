module Payments
  module Infrastructure
    module Adapters
      class OrderingPaymentGateway
        include Orders::Application::Ports::PaymentGateway

        CREATE_TARGET_SQL = <<~SQL.freeze
          SELECT public.payment_create_order_target(
            $1::uuid, $2::bigint, $3::varchar, $4::timestamptz
          ) AS payment_id
        SQL

        Snapshot = Orders::Application::Ports::PaymentGateway::Snapshot

        def create_or_lock_target(order_id:, amount:, currency_code:, now:)
          if guarded_runtime?
            return Persistence::PaymentRecord.connection.raw_connection.exec_params(
              CREATE_TARGET_SQL,
              [ order_id, amount, currency_code, now.iso8601(6) ]
            ).first.fetch("payment_id")
          end

          payment = Persistence::PaymentRecord.lock.find_by(order_id: order_id)
          if payment
            unless payment.target_amount == amount && payment.currency_code == currency_code &&
                payment.funding_status == "unpaid" && payment.attempt_activity == "idle" &&
                payment.successful_amount.zero? && payment.refunded_amount.zero? &&
                !payment.payment_attempt_records.exists?
              raise Orders::Application::Ports::PaymentGateway::TargetConflict,
                "Existing Payment is not an exact unused Order target"
            end
            return payment.id
          end

          Persistence::PaymentRecord.create!(
            order_id: order_id,
            target_amount: amount,
            currency_code: currency_code,
            created_at: now,
            updated_at: now
          ).id
        rescue PG::Error, KeyError => error
          raise Orders::Application::Ports::PaymentGateway::TargetConflict, error.message
        end

        alias_method :create_target, :create_or_lock_target

        def reference_for_order(order_id:)
          Persistence::PaymentRecord.find_by!(order_id: order_id).id
        end

        def lock_snapshot(order_id:)
          payment = Persistence::PaymentRecord.lock.find_by!(order_id: order_id)
          Snapshot.new(reference_id: payment.id, funding_status: payment.funding_status)
        end

        private

        def guarded_runtime?
          connection = Persistence::PaymentRecord.connection
          ActiveModel::Type::Boolean.new.cast(connection.select_value(<<~SQL))
            SELECT NOT (
              session_user = pg_get_userbyid(tables.relowner)
              OR pg_has_role(session_user, pg_get_userbyid(tables.relowner), 'MEMBER')
            )
            FROM pg_class AS tables
            WHERE tables.oid = 'public.payments'::regclass
          SQL
        end
      end
    end
  end
end
