require "json"

namespace :preparation do
  namespace :order_visibility do
    desc "Backfill the Orders-owned Preparation visibility source in bounded batches"
    task source_backfill: :environment do
      result = Orders::Infrastructure::Maintenance::PreparationVisibilitySourceBackfill.new(
        batch_size: Integer(ENV.fetch("BATCH_SIZE", "500"), 10),
        lock_timeout_ms: Integer(ENV.fetch("LOCK_TIMEOUT_MS", "1000"), 10),
        statement_timeout_ms: Integer(ENV.fetch("STATEMENT_TIMEOUT_MS", "30000"), 10)
      ).call(max_batches: ENV["MAX_BATCHES"]&.then { |value| Integer(value, 10) })
      puts JSON.generate(result.to_h)
    end

    desc "Reconcile Preparation visibility snapshots from the Orders-owned source"
    task reconcile: :environment do
      result = PreparationOrderVisibilityReconciliation.new(
        diagnostic_limit: Integer(ENV.fetch("DIAGNOSTIC_LIMIT", "100"), 10)
      ).call
      puts JSON.generate(result.to_h)
      abort "Preparation visibility reconciliation is incomplete" unless result.complete?
    end

    desc "Report bounded Preparation visibility mismatches"
    task verify: :environment do
      result = PreparationOrderVisibilityReconciliation.new(
        diagnostic_limit: Integer(ENV.fetch("DIAGNOSTIC_LIMIT", "100"), 10)
      ).call
      puts JSON.generate(result.to_h)
      abort "Preparation visibility evidence verification failed" unless result.complete?
    end

    desc "Validate the Preparation visibility constraint after evidence verification"
    task contract: :environment do
      result = PreparationOrderVisibilityReconciliation.new(
        diagnostic_limit: Integer(ENV.fetch("DIAGNOSTIC_LIMIT", "100"), 10)
      ).call
      abort "Preparation visibility evidence verification failed" unless result.complete?

      connection = ActiveRecord::Base.connection
      connection.transaction do
        connection.execute "SET LOCAL lock_timeout = '2s'"
        connection.execute "SET LOCAL statement_timeout = '30s'"
        connection.execute <<~SQL
          DO $contract$
          BEGIN
            IF EXISTS (
              SELECT 1
                FROM pg_constraint
               WHERE conrelid = 'public.preparation_tickets'::regclass
                 AND conname = 'preparation_tickets_order_created_at_present'
                 AND NOT convalidated
            ) THEN
              ALTER TABLE public.preparation_tickets
                VALIDATE CONSTRAINT preparation_tickets_order_created_at_present;
            END IF;
          END
          $contract$;
        SQL
        connection.execute <<~SQL
          ALTER TABLE public.preparation_tickets
            ALTER COLUMN order_created_at SET NOT NULL
        SQL
      end
      puts JSON.generate(status: "contracted")
    end
  end
end
