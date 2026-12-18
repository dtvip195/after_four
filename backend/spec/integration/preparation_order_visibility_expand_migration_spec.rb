require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Preparation Order visibility expand migration", :b2_database do
  self.use_transactional_tests = false

  PREPARATION_VISIBILITY_PRE_MIGRATION_VERSION = "20261217137100"
  PREPARATION_VISIBILITY_MIGRATION_VERSION = "20261217137200"

  it "backfills a populated prior schema in resumable batches while old writes remain compatible" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PREPARATION_VISIBILITY_PRE_MIGRATION_VERSION)
      fixture = database.with_active_record_connection { create_fixture(ticket_count: 5) }

      database.migrate_up!(version: PREPARATION_VISIBILITY_MIGRATION_VERSION)

      expect(database.query_value(<<~SQL)).to eq("YES")
        SELECT is_nullable
          FROM information_schema.columns
         WHERE table_schema = 'public'
           AND table_name = 'preparation_tickets'
           AND column_name = 'order_created_at'
      SQL
      expect(database.query_value(<<~SQL)).to eq("f")
        SELECT convalidated
          FROM pg_constraint
         WHERE conname = 'preparation_tickets_order_created_at_present'
      SQL
      expect(database.query_value(<<~SQL)).to eq("t")
        SELECT indisvalid
          FROM pg_index
         WHERE indexrelid = 'public.index_preparation_tickets_on_visibility_window'::regclass
      SQL

      lock = hold_ticket_lock(database, fixture.fetch(:ticket_ids).first)
      first_progress = run_backfill(database, batch_size: 2, max_batches: 1)
      expect(first_progress).to have_attributes(processed: 2, remaining: 3, batches: 1)
      expect(first_progress).not_to be_complete
      release_ticket_lock(lock)

      insert_legacy_ticket(database, fixture.fetch(:uninserted_ticket))
      expect(database.query_value(<<~SQL)).to eq("t")
        SELECT tickets.order_created_at = orders.created_at
          FROM public.preparation_tickets AS tickets
          JOIN public.orders AS orders ON orders.id = tickets.order_id
         WHERE tickets.id = '#{fixture.fetch(:uninserted_ticket).fetch(:ticket_id)}'
      SQL

      resumed_progress = run_backfill(database, batch_size: 2)
      expect(resumed_progress).to have_attributes(processed: 3, remaining: 0, batches: 2)
      expect(resumed_progress).to be_complete
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*)
          FROM public.preparation_tickets AS tickets
          JOIN public.orders AS orders ON orders.id = tickets.order_id
         WHERE tickets.order_created_at IS DISTINCT FROM orders.created_at
      SQL

      expect do
        database.execute(<<~SQL)
          UPDATE public.preparation_tickets
             SET order_created_at = order_created_at + interval '1 second'
           WHERE id = '#{fixture.fetch(:ticket_ids).last}'
        SQL
      end.to raise_error(PG::CheckViolation, /immutable|source_mismatch/i)
    end
  end

  private

  def run_backfill(database, batch_size:, max_batches: nil)
    database.with_active_record_connection do
      Preparation::Infrastructure::Maintenance::OrderVisibilityBackfill.new(
        connection: ActiveRecord::Base.connection,
        batch_size:
      ).call(max_batches:)
    end
  end

  def create_fixture(ticket_count:)
    brand = create(:brand_record)
    branch = create(:branch_record, brand:)
    actor = create(:identity_user_record, brand_id: brand.id)
    timestamps = ticket_count.succ.times.map { |index| Time.utc(2026, 12, 1, 8, index) }
    rows = timestamps.map.with_index do |created_at, index|
      order, payment = Orders::Infrastructure::Persistence::OrderRecord.transaction do
        order = Orders::Infrastructure::Persistence::OrderRecord.create!(
          branch_id: branch.id,
          created_by_actor_id: actor.id,
          order_number: "AF-MIGRATION-#{index}",
          channel: "takeaway",
          status: "confirmed",
          commercial_schema_version: 1,
          total_amount: 85_000,
          currency_code: "VND",
          creation_idempotency_key: "migration-order-#{SecureRandom.uuid}",
          creation_request_fingerprint: Digest::SHA256.hexdigest(SecureRandom.uuid),
          created_at:,
          updated_at: created_at
        )
        payment = Payments::Infrastructure::Persistence::PaymentRecord.create!(
          order_id: order.id,
          funding_status: "unpaid",
          attempt_activity: "idle",
          target_amount: 85_000,
          successful_amount: 0,
          refunded_amount: 0,
          currency_code: "VND"
        )
        [ order, payment ]
      end
      dispatch = create_dispatch(order:, payment:, branch:, created_at:)
      {
        ticket_id: SecureRandom.uuid,
        dispatch_id: dispatch.id,
        order_id: order.id,
        brand_id: brand.id,
        branch_id: branch.id,
        created_at:
      }
    end

    rows.first(ticket_count).each do |row|
      insert_legacy_ticket_sql(ActiveRecord::Base.connection.raw_connection, row)
    end
    {
      ticket_ids: rows.first(ticket_count).map { |row| row.fetch(:ticket_id) },
      uninserted_ticket: rows.last
    }
  end

  def create_dispatch(order:, payment:, branch:, created_at:)
    connection = ActiveRecord::Base.connection
    connection.execute(
      "ALTER TABLE public.preparation_dispatches " \
        "DISABLE TRIGGER preparation_dispatches_runtime_transition_guard"
    )
    Preparation::Infrastructure::Persistence::DispatchRecord.create!(
      order_id: order.id,
      payment_id: payment.id,
      branch_id: branch.id,
      status: "dispatched",
      idempotency_key: "migration-dispatch-#{SecureRandom.uuid}",
      requested_at: created_at,
      dispatched_at: created_at,
      created_at:,
      updated_at: created_at
    )
  ensure
    connection&.execute(
      "ALTER TABLE public.preparation_dispatches " \
        "ENABLE TRIGGER preparation_dispatches_runtime_transition_guard"
    )
  end

  def insert_legacy_ticket(database, row)
    database.with_sql_connection do |connection|
      insert_legacy_ticket_sql(connection, row)
    end
  end

  def insert_legacy_ticket_sql(connection, row)
    connection.exec(
      "ALTER TABLE public.preparation_tickets " \
        "DISABLE TRIGGER preparation_tickets_runtime_transition_guard"
    )
    parameters = [
      row.fetch(:ticket_id), row.fetch(:dispatch_id), row.fetch(:order_id),
      row.fetch(:brand_id), row.fetch(:branch_id), row.fetch(:created_at)
    ]
    connection.exec_params(<<~SQL, parameters)
      INSERT INTO public.preparation_tickets (
        id, preparation_dispatch_id, order_id, brand_id, branch_id,
        order_number_snapshot, source_snapshot_fingerprint, status, accepted_at,
        lock_version, created_at, updated_at, service_channel
      ) VALUES (
        $1, $2, $3, $4, $5,
        'AF-MIGRATION', '#{'a' * 64}', 'queued', $6::timestamptz,
        0, $6::timestamptz, $6::timestamptz, 'takeaway'
      )
    SQL
  ensure
    connection&.exec(
      "ALTER TABLE public.preparation_tickets " \
        "ENABLE TRIGGER preparation_tickets_runtime_transition_guard"
    )
  end

  def hold_ticket_lock(database, ticket_id)
    acquired = Queue.new
    release = Queue.new
    thread = Thread.new do
      database.with_sql_connection do |connection|
        connection.exec("BEGIN")
        connection.exec_params(
          "SELECT id FROM public.preparation_tickets WHERE id = $1 FOR UPDATE",
          [ ticket_id ]
        )
        acquired << true
        release.pop
        connection.exec("COMMIT")
      end
    end
    acquired.pop
    { thread:, release: }
  end

  def release_ticket_lock(lock)
    lock.fetch(:release) << true
    lock.fetch(:thread).join
  end
end
