require "rails_helper"
require "json"
require "pg"
require "timeout"
require_relative "../support/disposable_migration_database"

RSpec.describe "Stage B initial-branch peak-load rehearsal", :concurrency do
  self.use_transactional_tests = false

  CONCURRENT_ACTORS = 5
  ORDERS_PER_ACTOR = 6
  COMPLETION_TIMEOUT_SECONDS = 30

  it "settles and reads a documented one-Branch burst without loss or duplication" do
    DisposableMigrationDatabase.open do |database|
      database.load_structure!
      database.with_active_record_connection do
        evidence = run_peak_profile(database)

        RSpec.configuration.reporter.message(
          "STAGE_B_PEAK_LOAD_EVIDENCE=#{JSON.generate(evidence)}"
        )

        expect(evidence.fetch(:error_count)).to eq(0)
        expect(evidence.fetch(:timeout_count)).to eq(0)
        expect(evidence.fetch(:successful_operations)).to eq(evidence.fetch(:operation_count))
        expect(evidence.fetch(:settled_payments)).to eq(order_count)
        expect(evidence.fetch(:successful_attempts)).to eq(order_count)
        expect(evidence.fetch(:preparation_dispatches)).to eq(order_count)
        expect(evidence.fetch(:preparation_outbox_events)).to eq(order_count)
        expect(evidence.fetch(:duplicate_successful_attempt_groups)).to eq(0)
        expect(evidence.fetch(:max_pool_waiting)).to eq(0)
        expect(evidence.fetch(:max_waiting_database_locks)).to eq(0)
      end
    end
  end

  private

  def run_peak_profile(database)
    brand = create(:brand_record, name: "Stage B Peak Brand")
    branch = create(
      :branch_record,
      brand:,
      name: "Stage B Peak Branch",
      timezone_name: "Asia/Ho_Chi_Minh"
    )
    actors = CONCURRENT_ACTORS.times.map do |index|
      create(
        :identity_user_record,
        brand_id: brand.id,
        username: "stage-b-peak-actor-#{index}"
      )
    end
    orders = create_orders(branch:, actors:)
    work = orders.each_slice(ORDERS_PER_ACTOR).to_a
    latencies = Queue.new
    failures = Queue.new
    ready = Queue.new
    start = Queue.new
    samples = []
    sample_guard = Mutex.new
    connection = raw_connection(database.name)
    database_statistics_before = database_statistics(connection)
    pool = ActiveRecord::Base.connection_pool
    ActiveRecord::Base.connection_handler.clear_active_connections!(:all)

    workers = work.each_with_index.map do |actor_orders, actor_index|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          start.pop
          actor_orders.each_with_index do |order, order_index|
            measure_operation(latencies, failures, "cash_settlement") do
              result = PaymentComposition.confirm_cash(
                order_id: order.id,
                actor_id: actors.fetch(actor_index).id,
                amount: order.total_amount,
                currency_code: order.currency_code,
                idempotency_key: "stage-b-peak-cash-#{actor_index}-#{order_index}",
                clock: -> { Time.utc(2026, 12, 13, 4, 5, (actor_index * ORDERS_PER_ACTOR) + order_index) }
              )
              raise "cash settlement did not succeed" unless result.payment_attempt.status == "succeeded"
            end
            measure_operation(latencies, failures, "payment_status_read") do
              read_scope = OrderingInternalOrderReadScopeAdapter.new.call(branch_id: branch.id.to_s)
              query = PaymentComposition.payment_status_query(read_scope:)
              result = query.call(
                branch_reference: Payments::Application::Contracts::BranchReference.new(branch.id.to_s),
                order_reference: Payments::Application::Contracts::OrderReference.new(order.id.to_s)
              )
              raise "payment status was not fully paid" unless result.found? &&
                result.payment.funding_status == "fully_paid"
            end
          end
        end
      rescue StandardError => error
        failures << [ "worker", error.class.name ]
      end
    end

    CONCURRENT_ACTORS.times { ready.pop }
    sampler = Thread.new do
      while workers.any?(&:alive?)
        sample = database_sample(connection, pool)
        sample_guard.synchronize { samples << sample }
        sleep(0.002)
      end
    end

    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    CONCURRENT_ACTORS.times { start << true }
    timeout_count = 0
    begin
      Timeout.timeout(COMPLETION_TIMEOUT_SECONDS) { workers.each(&:join) }
    rescue Timeout::Error
      timeout_count = 1
      workers.each(&:kill)
    ensure
      sampler.join
    end
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
    connection.exec("SELECT pg_stat_force_next_flush()")
    database_statistics_after = database_statistics(connection)
    operation_latencies = drain_queue(latencies)
    errors = drain_queue(failures)
    connection.close

    counts = consistency_counts
    latency_values = operation_latencies.map { |entry| entry.fetch(:duration_ms) }
    {
      profile: "stage_b_initial_branch_peak_v1",
      rationale: "50-seat single Branch, five simultaneous operators, 30 checkout bursts",
      database: database.name,
      postgresql_version: database.server_version,
      concurrent_actors: CONCURRENT_ACTORS,
      orders: order_count,
      operation_count: order_count * 2,
      operation_mix: { cash_settlement: order_count, payment_status_read: order_count },
      duration_ms: milliseconds(elapsed),
      throughput_operations_per_second: ((order_count * 2) / elapsed).round(2),
      latency_ms: {
        min: latency_values.min.round(2),
        p50: percentile(latency_values, 50),
        p95: percentile(latency_values, 95),
        p99: percentile(latency_values, 99),
        max: latency_values.max.round(2)
      },
      successful_operations: operation_latencies.length,
      error_count: errors.length,
      safe_error_classes: errors.map(&:last).tally,
      timeout_count: timeout_count,
      max_database_connections: samples.map { |sample| sample.fetch(:database_connections) }.max.to_i,
      max_pool_busy: samples.map { |sample| sample.fetch(:pool_busy) }.max.to_i,
      max_pool_waiting: samples.map { |sample| sample.fetch(:pool_waiting) }.max.to_i,
      max_waiting_database_locks: samples.map { |sample| sample.fetch(:waiting_locks) }.max.to_i,
      database_statistics_delta: statistics_delta(
        database_statistics_before, database_statistics_after
      ),
      **counts
    }
  ensure
    connection&.close unless connection&.finished?
  end

  def create_orders(branch:, actors:)
    order_count.times.map do |index|
      actor = actors.fetch(index % actors.length)
      now = Time.utc(2026, 12, 13, 4, 0, index)
      order = create_order_draft_record(
        actor_id: actor.id,
        branch_id: branch.id,
        channel: index.even? ? "dine_in" : "takeaway",
        total_amount: 40_000 + (index % 5) * 5_000,
        currency_code: "VND",
        idempotency_key: "stage-b-peak-order-#{index}",
        now: now
      )
      confirm_order_record(
        order_id: order.id,
        actor_id: actor.id,
        idempotency_key: "stage-b-peak-confirm-#{index}",
        expected_version: order.lock_version,
        now: now + 1.minute
      )
    end
  end

  def measure_operation(latencies, failures, name)
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    latencies << {
      name: name,
      duration_ms: milliseconds(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at)
    }
  rescue StandardError => error
    failures << [ name, error.class.name ]
  end

  def database_sample(connection, pool)
    row = connection.exec(<<~SQL).first
      SELECT
        (SELECT count(*) FROM pg_stat_activity
          WHERE datname = current_database() AND pid <> pg_backend_pid()) AS database_connections,
        (SELECT count(*) FROM pg_locks
          WHERE database = (SELECT oid FROM pg_database WHERE datname = current_database())
            AND NOT granted) AS waiting_locks
    SQL
    pool_stat = pool.stat
    {
      database_connections: row.fetch("database_connections").to_i,
      waiting_locks: row.fetch("waiting_locks").to_i,
      pool_busy: pool_stat.fetch(:busy),
      pool_waiting: pool_stat.fetch(:waiting)
    }
  end

  def database_statistics(connection)
    connection.exec(<<~SQL).first.transform_values(&:to_i)
      SELECT xact_commit, xact_rollback, blks_read, blks_hit,
             temp_files, temp_bytes, deadlocks
      FROM pg_stat_database
      WHERE datname = current_database()
    SQL
  end

  def statistics_delta(before, after)
    after.to_h { |key, value| [ key, value - before.fetch(key) ] }
  end

  def consistency_counts
    {
      settled_payments: Payments::Infrastructure::Persistence::PaymentRecord
        .where(funding_status: "fully_paid").count,
      successful_attempts: Payments::Infrastructure::Persistence::PaymentAttemptRecord
        .where(status: "succeeded").count,
      preparation_dispatches: Preparation::Infrastructure::Persistence::DispatchRecord.count,
      preparation_outbox_events: OutboxEvent.where(event_type: "preparation.dispatch_requested").count,
      duplicate_successful_attempt_groups: Payments::Infrastructure::Persistence::PaymentAttemptRecord
        .where(status: "succeeded")
        .group(:payment_id)
        .having("count(*) > 1")
        .count
        .length
    }
  end

  def raw_connection(database_name)
    configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    PG.connect(
      host: configuration.fetch(:host),
      port: configuration.fetch(:port),
      user: configuration.fetch(:username),
      password: configuration.fetch(:password),
      dbname: database_name,
      application_name: "stage-b-peak-sampler"
    )
  end

  def drain_queue(queue)
    Array.new(queue.length) { queue.pop }
  end

  def percentile(values, percentage)
    sorted = values.sort
    sorted.fetch(((percentage / 100.0) * sorted.length).ceil - 1).round(2)
  end

  def milliseconds(duration)
    (duration * 1000).round(2)
  end

  def order_count
    CONCURRENT_ACTORS * ORDERS_PER_ACTOR
  end
end
