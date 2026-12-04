require "rails_helper"
require_relative "../../application/support/application_fakes"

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
    expect(Orders::Infrastructure::Persistence::OrderOperationReceiptRecord.where(order_id: order.id).count).to eq(2)
    expect(AuditEvent.where(branch_id: branch.id, event_type: "order.item_quantity_changed").count).to eq(1)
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
      expect(AuditEvent.where(branch_id: branch.id, event_type: "order.confirmed").count).to eq(1)
    else
      expect(persisted).to have_attributes(status: "draft", lock_version: 2)
      expect(persisted.items.sole).not_to be_confirmed
      expect(payments).to be_empty
      expect(AuditEvent.where(branch_id: branch.id, event_type: "order.confirmed")).to be_empty
    end
  ensure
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
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      clock: -> { NOW + 1.second }
    )
  end

  def confirm_use_case(quote_gateway)
    dependencies = OrderingComposition.dependencies
    Orders::Application::UseCases::Confirm.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quote_gateway,
      payment_gateway: dependencies.payment_gateway,
      audit_log: dependencies.audit_log,
      unit_of_work: Orders::Infrastructure::Persistence::ActiveRecordUnitOfWork.new(isolation: :repeatable_read),
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(300),
      clock: -> { NOW + 1.second }
    )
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
          start.pop
          yield(input)
        rescue StandardError => error
          error
        end
      end
    end
    inputs.length.times { ready.pop }
    inputs.length.times { start << true }
    threads.map(&:value)
  ensure
    threads&.each(&:join)
  end

  def cleanup(branch)
    return unless branch

    delete_audit_events_as_database_owner(AuditEvent.where(branch_id: branch.id))
    truncate_order_aggregates_as_database_owner
    delete_order_reference_fixture(branch.id)
  end
end
