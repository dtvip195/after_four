require "rails_helper"
require_relative "../../application/support/application_fakes"
require "timeout"

RSpec.describe "POS 2D Order operation concurrency", :concurrency do
  self.use_transactional_tests = false

  NOW = Time.utc(2026, 12, 4, 10, 0, 0)

  it "serializes concurrent Draft mutations and rejects the stale writer" do
    branch, order, item_id, quote_gateway = create_itemized_draft
    use_case = change_quantity_use_case(quote_gateway)
    inputs = [ 2, 3 ].map.with_index do |quantity, index|
      {
        authorization: authorization(branch, :item_update),
        order_id: order.id.to_s,
        item_id: item_id,
        quantity: quantity,
        idempotency_key: "concurrent-item-update-#{index}",
        expected_version: 1
      }
    end

    results = race(inputs) { |input| use_case.call(**input) }
    winner = results.grep(Orders::Application::UseCases::ChangeItemQuantity::Result).sole
    loser = results.grep(Orders::Domain::Errors::RuleViolation).sole
    persisted = OrderingComposition.dependencies.order_repository.lock(order.id.to_s)

    expect(loser.code).to eq("concurrent_modification")
    expect(persisted).to have_attributes(status: "draft", lock_version: 2)
    expect(persisted.items.sole.quantity).to eq(winner.order.items.sole.quantity)
    expect(persisted.total.amount).to eq(persisted.items.sole.line_total_amount)
    expect(Orders::Infrastructure::Persistence::OrderOperationReceiptRecord.where(order_id: order.id).count).to eq(3)
    expect(order_audit_events(branch, "orders.order.item_quantity_changed").count).to eq(1)
  ensure
    cleanup(branch)
  end

  it "merges concurrent adds of the same commercial line under the Order row lock" do
    branch, order, _item_id, quote_gateway = create_itemized_draft
    use_case = add_item_use_case(quote_gateway)
    inputs = 2.times.map do |index|
      {
        authorization: authorization(branch, :item_add),
        order_id: order.id.to_s,
        variant_id: quote_gateway.result.quote.variant_id,
        selections: {},
        quantity: 1,
        note: nil,
        idempotency_key: "concurrent-same-line-add-#{index}",
        expected_version: 1
      }
    end

    results = race(inputs) { |input| use_case.call(**input) }
    expect(results).to all(be_a(Orders::Application::UseCases::AddItem::Result))

    persisted = OrderingComposition.dependencies.order_repository.lock(order.id.to_s)
    expect(persisted).to have_attributes(status: "draft", lock_version: 3)
    expect(persisted.items).to have_attributes(size: 1)
    expect(persisted.items.sole).to have_attributes(quantity: 3)
    expect(persisted.total.amount).to eq(persisted.items.sole.line_total_amount)
    expect(
      Orders::Infrastructure::Persistence::OrderOperationReceiptRecord
        .where(order_id: order.id, operation_type: "item_add")
        .count
    ).to eq(3)
  ensure
    cleanup(branch)
  end

  it "serializes a Draft mutation racing confirmation without partial Payment or sold evidence" do
    branch, order, item_id, quote_gateway = create_itemized_draft
    change = change_quantity_use_case(quote_gateway)
    confirm = confirm_use_case(quote_gateway)
    operations = [
      -> {
        change.call(
          authorization: authorization(branch, :item_update),
          order_id: order.id.to_s,
          item_id: item_id,
          quantity: 2,
          idempotency_key: "mutation-confirm-race-update",
          expected_version: 1
        )
      },
      -> {
        confirm.call(
          authorization: authorization(branch, :confirm),
          order_id: order.id.to_s,
          idempotency_key: "mutation-confirm-race-confirm",
          expected_version: 1
        )
      }
    ]

    results = race(operations) { |operation| operation.call }
    persisted = OrderingComposition.dependencies.order_repository.lock(order.id.to_s)
    payments = Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: order.id)

    diagnostics = results.map do |result|
      [ result.class.name, result.respond_to?(:code) ? result.code : result.try(:message) ]
    end
    expect(results.count { |result| result.is_a?(Orders::Domain::Errors::RuleViolation) })
      .to eq(1), diagnostics.inspect
    expect(results.count { |result| !result.is_a?(StandardError) }).to eq(1)
    if persisted.status == "confirmed"
      expect(persisted.items).to all(be_confirmed)
      expect(payments.sole).to have_attributes(
        target_amount: persisted.total.amount,
        currency_code: persisted.total.currency_code
      )
      expect(order_audit_events(branch, "orders.order.confirmed").count).to eq(1)
      expect(confirmation_receipts(order).count).to eq(1)
    else
      expect(persisted).to have_attributes(status: "draft", lock_version: 2)
      expect(persisted.items.sole).not_to be_confirmed
      expect(payments).to be_empty
      expect(order_audit_events(branch, "orders.order.confirmed")).to be_empty
      expect(confirmation_receipts(order)).to be_empty
    end
  ensure
    cleanup(branch)
  end

  it "serializes two confirmations so exactly one terminal transition and Payment are committed" do
    branch, order, _item_id, quote_gateway = create_itemized_draft
    locked = Queue.new
    release = Queue.new
    waiting_backend = Queue.new
    first_repository = pause_after_lock_repository(locked:, release:)
    second_repository = signal_before_lock_repository(waiting_backend:)
    first = confirm_use_case_for(repository: first_repository, quote_gateway: quote_gateway)
    second = confirm_use_case_for(repository: second_repository, quote_gateway: quote_gateway)
    first_input = confirmation_input(branch, order, key: "concurrent-confirm-first")
    second_input = confirmation_input(branch, order, key: "concurrent-confirm-second")

    first_thread = run_in_connection do
      first.call(**first_input)
    end
    pop_with_timeout(locked, "first confirmation lock")
    second_thread = run_in_connection do
      second.call(**second_input)
    end
    expect_postgresql_lock_wait(pop_with_timeout(waiting_backend, "second confirmation backend"))
    release << true
    results = [
      thread_value_with_timeout(first_thread, "first confirmation"),
      thread_value_with_timeout(second_thread, "second confirmation")
    ]

    expect(results.grep(Orders::Application::UseCases::Confirm::Result).length).to eq(1)
    expect(results.grep(Orders::Domain::Errors::RuleViolation).length).to eq(1)
    persisted = OrderingComposition.dependencies.order_repository.lock(order.id.to_s)
    expect(persisted).to have_attributes(status: "confirmed", lock_version: 2)
    expect(persisted.items).to all(be_confirmed)
    expect(persisted.items.sole.terms.price_version_id).not_to be_nil
    expect(persisted.confirmation_idempotency_key).to eq("concurrent-confirm-first")
    expect(persisted.confirmation_request_fingerprint).to match(/\A[0-9a-f]{64}\z/)
    payment = Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: order.id).sole
    expect(payment).to have_attributes(
      target_amount: persisted.total.amount,
      currency_code: persisted.total.currency_code
    )
    expect(order_audit_events(branch, "orders.order.confirmed").count).to eq(1)
    expect(confirmation_receipts(order).count).to eq(1)
    replay = confirm_use_case(quote_gateway).call(**first_input)
    expect(replay).to have_attributes(replayed: true, payment_reference: payment.id)
  ensure
    release << true if release && first_thread&.alive?
    join_threads_with_timeout(first_thread, second_thread)
    cleanup(branch)
  end

  it "serializes confirmation ahead of Hold without producing a mixed terminal state" do
    branch, order, _item_id, quote_gateway = create_itemized_draft
    locked = Queue.new
    release = Queue.new
    waiting_backend = Queue.new
    confirm = confirm_use_case_for(
      repository: pause_after_lock_repository(locked:, release:),
      quote_gateway: quote_gateway
    )
    current = OrderingComposition.dependencies
    hold = Orders::Application::UseCases::Hold.new(
      order_repository: signal_before_lock_repository(waiting_backend:),
      payment_gateway: current.payment_gateway,
      audit_log: current.audit_log,
      unit_of_work: current.unit_of_work
    )
    confirmation = confirmation_input(branch, order, key: "confirm-hold-race-confirm")

    confirm_thread = run_in_connection do
      confirm.call(**confirmation)
    end
    pop_with_timeout(locked, "confirmation lock before Hold")
    hold_thread = run_in_connection do
      hold.call(
        order_id: order.id.to_s,
        actor_id: SecureRandom.uuid,
        reason: "manual review",
        idempotency_key: "confirm-hold-race-hold",
        expected_version: order.lock_version,
        now: NOW + 2.seconds
      )
    end
    expect_postgresql_lock_wait(pop_with_timeout(waiting_backend, "Hold backend"))
    release << true
    confirm_result = thread_value_with_timeout(confirm_thread, "confirmation before Hold")
    hold_result = thread_value_with_timeout(hold_thread, "Hold after confirmation")

    expect(confirm_result).to be_a(Orders::Application::UseCases::Confirm::Result)
    expect(hold_result).to be_a(Orders::Domain::Errors::RuleViolation)
    persisted = OrderingComposition.dependencies.order_repository.lock(order.id.to_s)
    expect(persisted).to have_attributes(status: "confirmed", hold_reason: nil, lock_version: 2)
    expect(persisted.items).to all(be_confirmed)
    expect(persisted.confirmation_idempotency_key).to eq("confirm-hold-race-confirm")
    expect(persisted.confirmation_request_fingerprint).to match(/\A[0-9a-f]{64}\z/)
    payment = Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: order.id).sole
    expect(payment).to have_attributes(
      target_amount: persisted.total.amount,
      currency_code: persisted.total.currency_code
    )
    expect(order_audit_events(branch, "orders.order.confirmed").count).to eq(1)
    expect(confirmation_receipts(order).count).to eq(1)
    replay = confirm_use_case(quote_gateway).call(**confirmation)
    expect(replay).to have_attributes(replayed: true, payment_reference: payment.id)
  ensure
    release << true if release && confirm_thread&.alive?
    join_threads_with_timeout(confirm_thread, hold_thread)
    cleanup(branch)
  end

  it "keeps an uncommitted confirmation invisible to Expire and preserves the Order-Payment invariant" do
    branch, order, _item_id, quote_gateway = create_itemized_draft
    saved = Queue.new
    release = Queue.new
    confirm = confirm_use_case_for(
      repository: pause_after_save_repository(saved:, release:),
      quote_gateway: quote_gateway
    )
    expire = OrderingComposition.expire_pending_use_case
    confirmation = confirmation_input(branch, order, key: "confirm-expire-race-confirm")

    confirm_thread = run_in_connection do
      confirm.call(**confirmation)
    end
    pop_with_timeout(saved, "uncommitted confirmation save")
    expire_thread = run_in_connection { expire.call(now: NOW + 10.minutes) }
    expire_result = thread_value_with_timeout(expire_thread, "Expire during confirmation")
    release << true
    confirm_result = thread_value_with_timeout(confirm_thread, "confirmation after Expire")

    expect(confirm_result).to be_a(Orders::Application::UseCases::Confirm::Result)
    expect(expire_result.expired_order_ids).to be_empty
    persisted = OrderingComposition.dependencies.order_repository.lock(order.id.to_s)
    payment = Payments::Infrastructure::Persistence::PaymentRecord.find_by!(order_id: order.id)
    expect(persisted).to have_attributes(status: "confirmed", lock_version: 2)
    expect(payment).to have_attributes(
      target_amount: persisted.total.amount,
      currency_code: persisted.total.currency_code
    )
    expect(persisted.confirmation_idempotency_key).to eq("confirm-expire-race-confirm")
    expect(persisted.confirmation_request_fingerprint).to match(/\A[0-9a-f]{64}\z/)
    expect(order_audit_events(branch, "orders.order.confirmed").count).to eq(1)
    expect(confirmation_receipts(order).count).to eq(1)
    replay = confirm_use_case(quote_gateway).call(**confirmation)
    expect(replay).to have_attributes(replayed: true, payment_reference: payment.id)
  ensure
    release << true if release && confirm_thread&.alive?
    join_threads_with_timeout(confirm_thread, expire_thread)
    cleanup(branch)
  end

  def create_itemized_draft
    branch = ensure_order_branch_record(SecureRandom.uuid)
    create_authorization = authorization(branch, :draft_create)
    draft = OrderingComposition.create_draft_use_case(clock: -> { NOW }).call(
      authorization: create_authorization,
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "concurrent-order-create-#{SecureRandom.uuid}"
    ).order
    quote_gateway = OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new
    quote = OrderingApplicationSpecSupport.accepted_quote_result(at: NOW).quote.with(branch_id: branch.id.to_s)
    quote_gateway.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(quote)
    add = Orders::Application::UseCases::AddItem.new(
      order_repository: OrderingComposition.dependencies.order_repository,
      quote_gateway: quote_gateway,
      receipt_repository: OrderingComposition.dependencies.receipt_repository,
      commercial_transition_boundary: OrderingComposition.dependencies.commercial_transition_boundary,
      audit_log: OrderingComposition.dependencies.audit_log,
      unit_of_work: OrderingComposition.dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { NOW }
    ).call(
      authorization: authorization(branch, :item_add),
      order_id: draft.id.to_s,
      variant_id: quote.variant_id,
      selections: {},
      quantity: 1,
      note: nil,
      idempotency_key: "concurrent-order-item-add-#{SecureRandom.uuid}",
      expected_version: 0
    )
    [ branch, add.order, add.item_id, quote_gateway ]
  end

  def change_quantity_use_case(quote_gateway)
    dependencies = OrderingComposition.dependencies
    Orders::Application::UseCases::ChangeItemQuantity.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quote_gateway,
      receipt_repository: dependencies.receipt_repository,
      repricing_acceptance_repository: dependencies.repricing_acceptance_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { NOW + 1.second }
    )
  end

  def add_item_use_case(quote_gateway)
    dependencies = OrderingComposition.dependencies
    Orders::Application::UseCases::AddItem.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quote_gateway,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { NOW + 1.second }
    )
  end

  def confirm_use_case(quote_gateway)
    dependencies = OrderingComposition.dependencies
    Orders::Application::UseCases::Confirm.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quote_gateway,
      payment_gateway: dependencies.payment_gateway,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: OrderingTransactionAdapter.new(isolation: :repeatable_read),
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(300),
      clock: -> { NOW + 1.second }
    )
  end

  def confirm_use_case_for(repository:, quote_gateway:)
    dependencies = OrderingComposition.dependencies
    Orders::Application::UseCases::Confirm.new(
      order_repository: repository,
      quote_gateway: quote_gateway,
      payment_gateway: dependencies.payment_gateway,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: OrderingTransactionAdapter.new(isolation: :repeatable_read),
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(300),
      clock: -> { NOW + 1.second }
    )
  end

  def confirmation_input(branch, order, key:)
    {
      authorization: authorization(branch, :confirm),
      order_id: order.id.to_s,
      idempotency_key: key,
      expected_version: order.lock_version
    }
  end

  def pause_after_lock_repository(locked:, release:)
    delegate = OrderingComposition.dependencies.order_repository
    wait_for_release = -> { pop_with_timeout(release, "paused repository release") }
    Class.new do
      define_method(:lock) do |order_id|
        order = delegate.lock(order_id)
        locked << true
        wait_for_release.call
        order
      end
      define_method(:save) { |order| delegate.save(order) }
    end.new
  end

  def signal_before_lock_repository(waiting_backend:)
    delegate = OrderingComposition.dependencies.order_repository
    Class.new do
      define_method(:lock) do |order_id|
        waiting_backend << ApplicationRecord.connection.select_value("SELECT pg_backend_pid()").to_i
        delegate.lock(order_id)
      end
      define_method(:save) { |order| delegate.save(order) }
      define_method(:expiration_candidate_ids) { |now:| delegate.expiration_candidate_ids(now: now) }
    end.new
  end

  def expect_postgresql_lock_wait(backend_pid, timeout: 5.seconds)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    observed = nil
    loop do
      observed = ApplicationRecord.connection.select_one(<<~SQL)
        SELECT state, wait_event_type, wait_event
          FROM pg_stat_activity
         WHERE pid = #{Integer(backend_pid)}
      SQL
      break if observed && observed.fetch("state") == "active" &&
        observed.fetch("wait_event_type") == "Lock"
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        raise "backend #{backend_pid} did not enter a PostgreSQL lock wait: #{observed.inspect}"
      end

      sleep 0.01
    end

    expect(observed.fetch("wait_event")).to be_present
  end

  def pause_after_save_repository(saved:, release:)
    delegate = OrderingComposition.dependencies.order_repository
    wait_for_release = -> { pop_with_timeout(release, "paused save release") }
    Class.new do
      define_method(:lock) { |order_id| delegate.lock(order_id) }
      define_method(:save) do |order|
        delegate.save(order)
        saved << true
        wait_for_release.call
      end
    end.new
  end

  def run_in_connection(&block)
    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        block.call
      rescue StandardError => error
        error
      end
    end
  end

  def authorization(branch, operation)
    issue_order_command_authorization(
      operation: operation,
      actor_id: SecureRandom.uuid,
      branch: branch,
      authorized_at: NOW
    )
  end

  def race(inputs)
    ready = Queue.new
    start = Queue.new
    threads = inputs.map do |input|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          pop_with_timeout(start, "race start")
          yield(input)
        rescue StandardError => error
          error
        end
      end
    end
    inputs.length.times { pop_with_timeout(ready, "race readiness") }
    inputs.length.times { start << true }
    threads.map.with_index do |thread, index|
      thread_value_with_timeout(thread, "race worker #{index + 1}")
    end
  ensure
    join_threads_with_timeout(*threads) if threads
  end

  def pop_with_timeout(queue, label, timeout: 5)
    Timeout.timeout(timeout) { queue.pop }
  rescue Timeout::Error
    raise "timed out waiting for #{label}"
  end

  def thread_value_with_timeout(thread, label, timeout: 5)
    unless thread.join(timeout)
      thread.kill
      raise "timed out waiting for #{label}"
    end

    thread.value
  end

  def join_threads_with_timeout(*threads, timeout: 5)
    timed_out = threads.compact.reject { |thread| thread.join(timeout) }
    timed_out.each(&:kill)
    raise "timed out joining #{timed_out.length} concurrency worker(s)" if timed_out.any?
  end

  def confirmation_receipts(order)
    Orders::Infrastructure::Persistence::OrderOperationReceiptRecord.where(
      order_id: order.id,
      operation_type: "confirm"
    )
  end

  def cleanup(branch)
    return unless branch

    delete_order_brand_audit_events(branch.brand_id)
    delete_audit_events_as_database_owner(AuditEvent.where(branch_id: branch.id))
    truncate_order_aggregates_as_database_owner
    delete_order_reference_fixture(branch.id)
  end

  def order_audit_events(branch, event_type)
    Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.where(
      brand_id: branch.brand_id,
      producer_key: "orders.pos_operations",
      event_type: event_type
    )
  end
end
