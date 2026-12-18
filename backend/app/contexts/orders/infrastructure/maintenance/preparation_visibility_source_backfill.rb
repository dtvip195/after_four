module Orders
  module Infrastructure
    module Maintenance
      class PreparationVisibilitySourceBackfill
        Result = Data.define(
          :processed, :remaining, :batches, :last_order_id, :status
        )

        DEFAULT_BATCH_SIZE = 500
        MAX_BATCH_SIZE = 10_000
        DEFAULT_LOCK_TIMEOUT_MS = 1_000
        DEFAULT_STATEMENT_TIMEOUT_MS = 30_000
        ADVISORY_LOCK_KEY = 1_384_716_204
        CHECKPOINT_TABLE = "public.orders_preparation_visibility_backfill_runs"
        SOURCE_TABLE = "public.orders_preparation_visibility_sources"

        def initialize(
          connection: ActiveRecord::Base.connection,
          batch_size: DEFAULT_BATCH_SIZE,
          lock_timeout_ms: DEFAULT_LOCK_TIMEOUT_MS,
          statement_timeout_ms: DEFAULT_STATEMENT_TIMEOUT_MS
        )
          @connection = connection
          @batch_size = bounded_integer(batch_size, :batch_size, maximum: MAX_BATCH_SIZE)
          @lock_timeout_ms = bounded_integer(lock_timeout_ms, :lock_timeout_ms)
          @statement_timeout_ms = bounded_integer(statement_timeout_ms, :statement_timeout_ms)
        end

        def call(max_batches: nil)
          max_batches = bounded_integer(max_batches, :max_batches) unless max_batches.nil?
          @backfill_lock_was_acquired = false
          with_backfill_lock do
            ensure_checkpoint
            processed = 0
            batches = 0
            last_order_id = checkpoint.fetch("last_order_id")

            start_checkpoint
            loop do
              break if max_batches && batches >= max_batches

              result = backfill_batch(last_order_id)
              break if result.nil?

              processed += result.fetch("processed_count").to_i
              batches += 1
              last_order_id = result.fetch("last_order_id")
            end

            remaining = remaining_count
            status = remaining.zero? ? "complete" : "running"
            finish_checkpoint(status:, last_order_id:, processed:)
            Result.new(
              processed:, remaining:, batches:, last_order_id:, status:
            )
          end
        rescue ActiveRecord::LockWaitTimeout, ActiveRecord::StatementInvalid => error
          mark_checkpoint_blocked(error.message.to_s.byteslice(0, 2_000)) if @backfill_lock_was_acquired
          raise
        end

        private

        attr_reader :connection, :batch_size, :lock_timeout_ms, :statement_timeout_ms

        def with_backfill_lock
          acquired = connection.select_value("SELECT pg_try_advisory_lock(#{ADVISORY_LOCK_KEY})")
          unless ActiveModel::Type::Boolean.new.cast(acquired)
            raise ActiveRecord::LockWaitTimeout, "preparation visibility backfill is already running"
          end

          @backfill_lock_acquired = true
          @backfill_lock_was_acquired = true
          yield
        ensure
          if @backfill_lock_acquired
            connection.select_value("SELECT pg_advisory_unlock(#{ADVISORY_LOCK_KEY})")
            @backfill_lock_acquired = false
          end
        end

        def ensure_checkpoint
          connection.execute(<<~SQL)
            INSERT INTO public.orders_preparation_visibility_backfill_runs (id, updated_at)
            VALUES (1, clock_timestamp())
            ON CONFLICT (id) DO NOTHING
          SQL
        end

        def checkpoint
          connection.select_one(<<~SQL)
            SELECT last_order_id, processed_count, status
              FROM public.orders_preparation_visibility_backfill_runs
             WHERE id = 1
             FOR UPDATE
          SQL
        end

        def backfill_batch(last_order_id)
          result = nil
          connection.transaction(requires_new: true) do
            set_local_timeout("lock_timeout", lock_timeout_ms)
            set_local_timeout("statement_timeout", statement_timeout_ms)
            result = connection.exec_query(
              backfill_sql,
              "preparation visibility source backfill",
              [ bind("last_order_id", last_order_id), bind("batch_size", batch_size) ]
            ).first
          end
          return nil if result.fetch("processed_count").to_i.zero?

          result
        end

        def remaining_count
          connection.select_value(<<~SQL).to_i
            SELECT count(*)
              FROM public.orders AS orders
              LEFT JOIN public.orders_preparation_visibility_sources AS sources ON sources.order_id = orders.id
             WHERE sources.order_id IS NULL
          SQL
        end

        def start_checkpoint
          connection.execute(<<~SQL)
            UPDATE public.orders_preparation_visibility_backfill_runs
               SET status = 'running',
                   started_at = COALESCE(started_at, clock_timestamp()),
                   updated_at = clock_timestamp()
             WHERE id = 1
          SQL
        end

        def finish_checkpoint(status:, last_order_id:, processed:)
          connection.exec_query(
            finish_checkpoint_sql,
            "finish preparation visibility backfill",
            [ bind("status", status), bind("last_order_id", last_order_id), bind("processed", processed) ]
          )
        end

        def mark_checkpoint_blocked(error_message)
          connection.exec_query(
            "UPDATE public.orders_preparation_visibility_backfill_runs SET status = 'blocked', last_error = $1, updated_at = clock_timestamp() WHERE id = 1",
            "block preparation visibility backfill",
            [ bind("last_error", error_message) ]
          )
        end

        def backfill_sql
          <<~SQL
            WITH batch AS (
              SELECT orders.id, branches.brand_id, orders.branch_id, orders.created_at
                FROM public.orders AS orders
                JOIN public.branches AS branches ON branches.id = orders.branch_id
               WHERE ($1::uuid IS NULL OR orders.id > $1::uuid)
               ORDER BY orders.id
               LIMIT $2
               FOR UPDATE OF orders
            ), upserted AS (
              INSERT INTO public.orders_preparation_visibility_sources (
                order_id, brand_id, branch_id, order_created_at,
                source_snapshot_fingerprint, created_at, updated_at
              )
              SELECT id, brand_id, branch_id, created_at,
                encode(public.digest(convert_to(id::text || ':' || branch_id::text || ':' || created_at::text, 'UTF8'), 'sha256'), 'hex'),
                clock_timestamp(), clock_timestamp()
              FROM batch
              ON CONFLICT (order_id) DO UPDATE SET
                brand_id = EXCLUDED.brand_id,
                branch_id = EXCLUDED.branch_id,
                order_created_at = EXCLUDED.order_created_at,
                source_snapshot_fingerprint = EXCLUDED.source_snapshot_fingerprint,
                updated_at = EXCLUDED.updated_at
              RETURNING order_id
            )
            SELECT count(*)::integer AS processed_count,
                   max(order_id::text)::uuid AS last_order_id
              FROM upserted
          SQL
        end

        def finish_checkpoint_sql
          <<~SQL
            UPDATE public.orders_preparation_visibility_backfill_runs
               SET status = $1::varchar,
                   last_order_id = COALESCE($2::uuid, last_order_id),
                   processed_count = processed_count + $3::bigint,
                   completed_at = CASE WHEN $1::varchar = 'complete' THEN clock_timestamp() ELSE completed_at END,
                   updated_at = clock_timestamp()
             WHERE id = 1
          SQL
        end

        def set_local_timeout(setting, milliseconds)
          raise ArgumentError, "unsupported timeout setting" unless %w[lock_timeout statement_timeout].include?(setting)

          connection.exec_query(
            "SELECT set_config('#{setting}', $1, true)",
            "set #{setting}",
            [ bind(setting, "#{milliseconds}ms") ]
          )
        end

        def bind(name, value)
          ActiveRecord::Relation::QueryAttribute.new(name, value, ActiveRecord::Type::String.new)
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
