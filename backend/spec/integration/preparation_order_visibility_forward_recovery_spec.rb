require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Preparation Order visibility forward recovery", :b2_database do
  self.use_transactional_tests = false

  it "backfills the Orders-owned source in resumable batches and reports scoped mismatches" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      seed_orders_without_the_source_trigger(database)

      functions = database.execute(<<~SQL).to_a
        SELECT proname,
               prosecdef::text AS security_definer,
               array_to_string(proconfig, ',') AS settings,
               has_function_privilege('public', oid, 'EXECUTE')::text AS public_execute
          FROM pg_proc
         WHERE oid IN (
           'public.orders_publish_preparation_visibility_source()'::regprocedure,
           'public.fill_preparation_order_visibility_snapshot()'::regprocedure
         )
         ORDER BY proname
      SQL
      expect(functions).to all(include(
        "security_definer" => "true",
        "settings" => "search_path=pg_catalog, public",
        "public_execute" => "false"
      ))

      database.with_active_record_connection do
        first = Orders::Infrastructure::Maintenance::PreparationVisibilitySourceBackfill.new(
          connection: ActiveRecord::Base.connection,
          batch_size: 1
        ).call(max_batches: 1)
        expect(first).to have_attributes(processed: 1, remaining: 2, status: "running")

        resumed = Orders::Infrastructure::Maintenance::PreparationVisibilitySourceBackfill.new(
          connection: ActiveRecord::Base.connection,
          batch_size: 1
        ).call
        expect(resumed).to have_attributes(processed: 2, remaining: 0, status: "complete")
      end

      database.execute(<<~SQL)
        INSERT INTO public.orders (
          id, branch_id, created_by_actor_id, order_number, channel, status,
          total_amount, currency_code, creation_idempotency_key, lock_version,
          created_at, updated_at, creation_request_fingerprint,
          commercial_schema_version, gross_total_amount, loyalty_redemption_amount
        ) VALUES (
          '00000000-0000-0000-0000-00000000f401',
          '00000000-0000-0000-0000-00000000f101',
          '00000000-0000-0000-0000-00000000f491',
          'H4-SPEC-CONCURRENT', 'takeaway', 'draft', 0, 'VND',
          'h4-spec-concurrent', 0, clock_timestamp(), clock_timestamp(),
          repeat('a', 64), 1, 0, 0
        )
      SQL
      expect(
        database.query_value(<<~SQL)
          SELECT count(*)
            FROM public.orders_preparation_visibility_sources
           WHERE order_id = '00000000-0000-0000-0000-00000000f401'
        SQL
      ).to eq("1")

      insert_invalid_tickets(database)
      database.with_active_record_connection do
        result = PreparationOrderVisibilityReconciliation.new(
          connection: ActiveRecord::Base.connection,
          diagnostic_limit: 20
        ).call

        expect(result).not_to be_complete
        expect(result.remaining).to eq(3)
        expect(result.mismatches.map { |entry| entry.fetch(:kind) }).to contain_exactly(
          "missing_order", "branch_mismatch", "brand_branch_mismatch"
        )
        expect(result.mismatches.sum { |entry| entry.fetch(:count) }).to eq(3)
      end
    end
  end

  it "fails on a locked row without advancing the checkpoint and resumes after release" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      seed_orders_without_the_source_trigger(database)

      database.with_sql_connection do |holder|
        holder.exec("BEGIN")
        holder.exec(<<~SQL)
          SELECT id
            FROM public.orders
           WHERE id = '00000000-0000-0000-0000-00000000f201'
           FOR UPDATE
        SQL

        database.with_active_record_connection do
          expect {
            Orders::Infrastructure::Maintenance::PreparationVisibilitySourceBackfill.new(
              connection: ActiveRecord::Base.connection,
              batch_size: 1,
              lock_timeout_ms: 100,
              statement_timeout_ms: 5_000
            ).call
          }.to raise_error(ActiveRecord::LockWaitTimeout)
          expect(database.query_value(<<~SQL)).to eq("blocked")
            SELECT status FROM public.orders_preparation_visibility_backfill_runs WHERE id = 1
          SQL
        end

        holder.exec("ROLLBACK")
      end

      database.with_active_record_connection do
        result = Orders::Infrastructure::Maintenance::PreparationVisibilitySourceBackfill.new(
          connection: ActiveRecord::Base.connection,
          batch_size: 2
        ).call
        expect(result.status).to eq("complete")
        expect(result.remaining).to eq(0)
      end
    end
  end

  it "replays the published snapshot boundary through the forward migrations" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: 20261217137200)
      database.migrate_up!(version: 20261218110000)
      database.migrate_up!(version: 20261218110100)

      expect(database.migrate_up!(version: 20261218110000)).to be_success
      expect(database.migrate_up!(version: 20261218110100)).to be_success
      expect(database.migration_versions).to include("20261218110000", "20261218110100")
      expect(database.query_value(<<~SQL)).to eq("2")
        SELECT count(*)
          FROM pg_trigger
         WHERE tgname IN (
           'orders_publish_preparation_visibility_source',
           'preparation_tickets_fill_order_visibility_snapshot'
         )
      SQL
    end
  end

  private

  def seed_orders_without_the_source_trigger(database)
    database.execute(<<~SQL)
      INSERT INTO public.brands (id, name, slug, created_at, updated_at)
      VALUES ('00000000-0000-0000-0000-00000000f001', 'H4 Spec Brand', 'h4-spec-brand', clock_timestamp(), clock_timestamp());
      INSERT INTO public.branches (id, brand_id, name, timezone_name, created_at, updated_at)
      VALUES ('00000000-0000-0000-0000-00000000f101', '00000000-0000-0000-0000-00000000f001', 'H4 Spec Branch', 'Asia/Tokyo', clock_timestamp(), clock_timestamp());
      ALTER TABLE public.orders DISABLE TRIGGER ALL;
      INSERT INTO public.orders (
        id, branch_id, created_by_actor_id, order_number, channel, status,
        total_amount, currency_code, creation_idempotency_key, confirmed_at,
        lock_version, created_at, updated_at, creation_request_fingerprint,
        commercial_schema_version, gross_total_amount, loyalty_redemption_amount
      )
      SELECT
        ('00000000-0000-0000-0000-00000000f20' || seq)::uuid,
        '00000000-0000-0000-0000-00000000f101', gen_random_uuid(),
        'H4-SPEC-' || seq, 'takeaway', 'confirmed', 85000, 'VND',
        'h4-spec-' || seq, clock_timestamp(), 0, clock_timestamp(), clock_timestamp(),
        repeat('a', 64), 1, 85000, 0
      FROM generate_series(1, 3) AS seq;
      ALTER TABLE public.orders ENABLE TRIGGER ALL;
    SQL
  end

  def insert_invalid_tickets(database)
    database.execute(<<~SQL)
      ALTER TABLE public.preparation_tickets DISABLE TRIGGER ALL;
      INSERT INTO public.preparation_tickets (
        id, preparation_dispatch_id, order_id, brand_id, branch_id,
        order_number_snapshot, source_snapshot_fingerprint, status,
        accepted_at, lock_version, created_at, updated_at, service_channel,
        order_created_at
      ) VALUES
        ('00000000-0000-0000-0000-00000000fa01', gen_random_uuid(), gen_random_uuid(),
         '00000000-0000-0000-0000-00000000f001', '00000000-0000-0000-0000-00000000f101',
         'H4-SPEC-MISSING', repeat('c', 64), 'queued', clock_timestamp(), 0,
         clock_timestamp(), clock_timestamp(), 'takeaway', clock_timestamp()),
        ('00000000-0000-0000-0000-00000000fa02', gen_random_uuid(),
         '00000000-0000-0000-0000-00000000f201',
         '00000000-0000-0000-0000-00000000f001', '00000000-0000-0000-0000-00000000f102',
         'H4-SPEC-BRANCH', repeat('d', 64), 'queued', clock_timestamp(), 0,
         clock_timestamp(), clock_timestamp(), 'takeaway', clock_timestamp()),
        ('00000000-0000-0000-0000-00000000fa03', gen_random_uuid(),
         '00000000-0000-0000-0000-00000000f201',
         '00000000-0000-0000-0000-00000000f002', '00000000-0000-0000-0000-00000000f201',
         'H4-SPEC-BRAND', repeat('e', 64), 'queued', clock_timestamp(), 0,
         clock_timestamp(), clock_timestamp(), 'takeaway', clock_timestamp());
      ALTER TABLE public.preparation_tickets ENABLE TRIGGER ALL;
    SQL
  end
end
