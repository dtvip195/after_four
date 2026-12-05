module Payments
  module Infrastructure
    module Persistence
      class ActiveRecordPaymentRepository
        include Application::Ports::PaymentRepository

        def initialize(mapper: PaymentMapper.new)
          @mapper = mapper
          @locked_records = {}
        end

        def lock_by_order_id(order_id)
          relation = guarded_runtime?(PaymentRecord.connection) ? PaymentRecord : PaymentRecord.lock
          record = relation.find_by!(order_id: order_id.to_s)
          locked_records[record.id.to_s] = record
          mapper.to_domain(record)
        rescue ActiveRecord::RecordNotFound => error
          raise Application::Ports::PaymentRepository::NotFound, cause: error
        end

        APPLY_SQL = <<~SQL.freeze
          SELECT public.payment_apply_settlement_transition(
            $1::uuid, $2::uuid, $3::varchar, $4::varchar, $5::bigint, $6::bigint,
            $7::varchar, $8::varchar, $9::uuid, $10::timestamptz, $11::varchar,
            $12::varchar, $13::bigint, $14::bigint, $15::timestamptz
          )
        SQL

        def save(payment, transaction: nil, transition_context_id: nil)
          record = locked_records.fetch(payment.id.to_s) do
            raise Application::Ports::PaymentRepository::PaymentNotLocked,
              "Payment must be locked through this repository before it can be saved"
          end
          if guarded_runtime?(record.class.connection)
            persist_guarded!(payment, transaction:, transition_context_id:)
            return
          end

          persisted_attempt_ids = record.payment_attempt_records.pluck(:id).map(&:to_s)
          payment.attempts.each do |attempt|
            if persisted_attempt_ids.include?(attempt.id.to_s)
              attempt_record = record.payment_attempt_records.lock.find(attempt.id.to_s)
              mapper.apply_attempt(attempt, attempt_record)
              attempt_record.save! if attempt_record.changed?
            else
              PaymentAttemptRecord.create!(mapper.attempt_attributes(attempt))
            end
          end
          mapper.apply(payment, record).save!
        end

        private

        attr_reader :mapper, :locked_records

        def persist_guarded!(payment, transaction:, transition_context_id:)
          raise Application::Ports::PaymentRepository::PaymentNotLocked unless transaction && transition_context_id

          attempt = payment.attempts.last
          transaction.connection.raw_connection.exec_params(
            APPLY_SQL,
            [
              transition_context_id, attempt.id.to_s, attempt.method, attempt.status,
              attempt.requested_amount, attempt.confirmed_amount, attempt.currency_code,
              attempt.idempotency_key, attempt.confirmed_by_actor_id,
              attempt.confirmed_at&.iso8601(6), attempt.failure_code, payment.funding_status,
              payment.successful_amount, payment.refunded_amount, payment.fully_settled_at&.iso8601(6)
            ]
          )
        rescue PG::Error
          raise Application::Ports::PaymentRepository::PaymentNotLocked,
            "Payment settlement transition was rejected"
        end

        def guarded_runtime?(connection)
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
