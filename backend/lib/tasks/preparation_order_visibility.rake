require "json"

namespace :preparation do
  namespace :order_visibility do
    desc "Backfill immutable Preparation Order visibility snapshots in bounded batches"
    task backfill: :environment do
      max_batches = ENV["MAX_BATCHES"]&.then { |value| Integer(value, 10) }
      result = Preparation::Infrastructure::Maintenance::OrderVisibilityBackfill.new(
        batch_size: Integer(ENV.fetch("BATCH_SIZE", "1000"), 10),
        lock_timeout_ms: Integer(ENV.fetch("LOCK_TIMEOUT_MS", "1000"), 10),
        statement_timeout_ms: Integer(ENV.fetch("STATEMENT_TIMEOUT_MS", "30000"), 10)
      ).call(max_batches:)
      puts JSON.generate(
        processed: result.processed,
        remaining: result.remaining,
        batches: result.batches,
        complete: result.complete?
      )
      if max_batches.nil? && !result.complete?
        abort "Preparation visibility backfill stopped with unresolved rows"
      end
    end

    desc "Verify every Preparation visibility snapshot matches immutable Orders evidence"
    task verify: :environment do
      mismatch_count = ActiveRecord::Base.connection.select_value(<<~SQL).to_i
        SELECT count(*)
          FROM public.preparation_tickets AS tickets
          LEFT JOIN public.orders AS orders
            ON orders.id = tickets.order_id
           AND orders.branch_id = tickets.branch_id
         WHERE tickets.order_created_at IS DISTINCT FROM orders.created_at
      SQL
      puts JSON.generate(mismatch_count:)
      abort "Preparation visibility evidence verification failed" if mismatch_count.positive?
    end
  end
end
