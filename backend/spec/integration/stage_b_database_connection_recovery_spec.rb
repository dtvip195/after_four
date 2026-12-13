require "rails_helper"
require "json"
require "pg"

RSpec.describe "Stage B database connection recovery", :concurrency do
  self.use_transactional_tests = false

  it "rolls back an interrupted cash settlement and permits one clean retry" do
    actor_id = SecureRandom.uuid
    now = Time.utc(2026, 12, 13, 7, 0, 0)
    order = create_order_draft_record(
      actor_id: actor_id,
      branch_id: SecureRandom.uuid,
      channel: "takeaway",
      total_amount: 80_000,
      currency_code: "VND",
      idempotency_key: "stage-b-database-loss-order",
      now: now
    )
    confirm_order_record(
      order_id: order.id,
      actor_id: actor_id,
      idempotency_key: "stage-b-database-loss-confirm",
      expected_version: order.lock_version,
      now: now
    )
    blocker = raw_connection
    observer = raw_connection
    blocker.exec("BEGIN")
    blocker.exec_params("SELECT id FROM public.orders WHERE id = $1::uuid FOR UPDATE", [ order.id ])
    backend_pid = Queue.new

    worker = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        backend_pid << connection.select_value("SELECT pg_backend_pid()").to_i
        PaymentComposition.confirm_cash(
          order_id: order.id,
          actor_id: actor_id,
          amount: order.total_amount,
          currency_code: order.currency_code,
          idempotency_key: "stage-b-database-loss-settlement",
          clock: -> { now + 1.minute }
        )
      rescue StandardError => error
        error
      end
    end
    pid = backend_pid.pop
    wait_for_row_lock!(observer, pid)
    recovery_started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    terminated = observer.exec_params("SELECT pg_terminate_backend($1::integer)", [ pid ])
      .getvalue(0, 0)
    blocker.exec("ROLLBACK")

    failure = worker.value
    expect(terminated).to eq("t")
    expect(failure).to be_a(StandardError)
    ActiveRecord::Base.connection_handler.clear_active_connections!(:all)
    expect(payment_for(order).reload).to have_attributes(
      funding_status: "unpaid",
      successful_amount: 0
    )
    expect(payment_for(order).payment_attempt_records).to be_empty
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id))
      .to be_empty

    retry_result = PaymentComposition.confirm_cash(
      order_id: order.id,
      actor_id: actor_id,
      amount: order.total_amount,
      currency_code: order.currency_code,
      idempotency_key: "stage-b-database-loss-settlement",
      clock: -> { now + 2.minutes }
    )
    recovery_duration_ms = (
      (Process.clock_gettime(Process::CLOCK_MONOTONIC) - recovery_started_at) * 1_000
    ).round(2)
    expect(retry_result.payment_attempt).to have_attributes(status: "succeeded")
    expect(payment_for(order).reload).to have_attributes(
      funding_status: "fully_paid",
      successful_amount: 80_000
    )
    expect(payment_for(order).payment_attempt_records.where(status: "succeeded").count).to eq(1)
    expect(
      Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id).count
    ).to eq(1)
    RSpec.configuration.reporter.message(
      "STAGE_B_DATABASE_RECOVERY_EVIDENCE=#{JSON.generate({
        interrupted_backend_pid: pid,
        backend_terminated: terminated == "t",
        interrupted_result: failure.class.name,
        recovery_duration_ms: recovery_duration_ms,
        successful_attempts: payment_for(order).payment_attempt_records
          .where(status: "succeeded").count,
        preparation_dispatches: Preparation::Infrastructure::Persistence::DispatchRecord
          .where(order_id: order.id).count
      })}"
    )
  ensure
    blocker&.exec("ROLLBACK") if blocker && !blocker.finished? && blocker.transaction_status != PG::PQTRANS_IDLE
    blocker&.close unless blocker&.finished?
    observer&.close unless observer&.finished?
    worker&.join(5)
    cleanup_order(order)
  end

  private

  def wait_for_row_lock!(connection, pid)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    loop do
      row = connection.exec_params(<<~SQL, [ pid ]).first
        SELECT wait_event_type, wait_event
          FROM pg_stat_activity
         WHERE pid = $1::integer
      SQL
      return if row && row.fetch("wait_event_type") == "Lock"
      raise "Settlement worker did not reach the Order row lock" if
        Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

      Thread.pass
    end
  end

  def raw_connection
    configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    PG.connect(
      host: configuration.fetch(:host),
      port: configuration.fetch(:port),
      user: configuration.fetch(:username),
      password: configuration.fetch(:password),
      dbname: configuration.fetch(:database),
      application_name: "stage-b-database-loss-rehearsal"
    )
  end

  def cleanup_order(order)
    return unless order&.persisted?

    delete_audit_events_as_database_owner(AuditEvent.where(branch_id: order.branch_id))
    truncate_order_aggregates_as_database_owner
    delete_order_reference_fixture(order.branch_id)
  end
end
