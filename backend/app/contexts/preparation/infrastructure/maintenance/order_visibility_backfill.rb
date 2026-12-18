module Preparation
  module Infrastructure
    module Maintenance
      class OrderVisibilityBackfill
        Result = Data.define(:processed, :remaining, :batches) do
          def complete?
            remaining.zero?
          end
        end

        DEFAULT_BATCH_SIZE = 1_000
        MAX_BATCH_SIZE = 10_000

        def initialize(
          connection: ActiveRecord::Base.connection,
          batch_size: DEFAULT_BATCH_SIZE,
          lock_timeout_ms: 1_000,
          statement_timeout_ms: 30_000
        )
          @connection = connection
          @batch_size = bounded_integer(batch_size, :batch_size, maximum: MAX_BATCH_SIZE)
          @lock_timeout_ms = bounded_integer(lock_timeout_ms, :lock_timeout_ms)
          @statement_timeout_ms = bounded_integer(statement_timeout_ms, :statement_timeout_ms)
        end

        def call(max_batches: nil)
          max_batches = bounded_integer(max_batches, :max_batches) unless max_batches.nil?
          processed = 0
          batches = 0

          loop do
            break if max_batches && batches >= max_batches

            updated = backfill_batch
            break if updated.zero?

            processed += updated
            batches += 1
          end

          Result.new(processed:, remaining: remaining_count, batches:)
        end

        private

        attr_reader :connection, :batch_size, :lock_timeout_ms, :statement_timeout_ms

        def backfill_batch
          result = nil
          connection.transaction(requires_new: true) do
            set_local_timeout("lock_timeout", lock_timeout_ms)
            set_local_timeout("statement_timeout", statement_timeout_ms)
            result = connection.raw_connection.exec_params(<<~SQL, [ batch_size ]).first
              WITH candidates AS (
                SELECT tickets.id
                  FROM public.preparation_tickets AS tickets
                 WHERE tickets.order_created_at IS NULL
                 ORDER BY tickets.id
                 LIMIT $1
                   FOR UPDATE SKIP LOCKED
              ), updated AS (
                UPDATE public.preparation_tickets AS tickets
                   SET order_created_at = orders.created_at
                  FROM candidates, public.orders AS orders
                 WHERE tickets.id = candidates.id
                   AND orders.id = tickets.order_id
                   AND orders.branch_id = tickets.branch_id
                RETURNING tickets.id
              )
              SELECT
                (SELECT count(*) FROM candidates) AS selected_count,
                (SELECT count(*) FROM updated) AS updated_count
            SQL
            if result.fetch("selected_count").to_i != result.fetch("updated_count").to_i
              raise ActiveRecord::MigrationError,
                "Preparation visibility backfill found a ticket without exact Order evidence"
            end
          end
          result.fetch("updated_count").to_i
        end

        def set_local_timeout(name, milliseconds)
          connection.raw_connection.exec_params(
            "SELECT pg_catalog.set_config($1, $2, true)",
            [ name, "#{milliseconds}ms" ]
          )
        end

        def remaining_count
          result = nil
          connection.transaction(requires_new: true) do
            set_local_timeout("lock_timeout", lock_timeout_ms)
            set_local_timeout("statement_timeout", statement_timeout_ms)
            result = connection.select_value(<<~SQL)
              SELECT count(*)
                FROM public.preparation_tickets
               WHERE order_created_at IS NULL
            SQL
          end
          result.to_i
        end

        def bounded_integer(value, name, maximum: nil)
          integer = Integer(value)
          if integer <= 0 || (maximum && integer > maximum)
            raise ArgumentError, "#{name} is outside the supported range"
          end
          integer
        rescue TypeError, ArgumentError
          raise ArgumentError, "#{name} is outside the supported range"
        end
      end
    end
  end
end
