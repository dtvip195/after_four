require "rails_helper"
require_relative "../../application/support/application_fakes"

RSpec.describe "POS 2D confirmation transaction failure atomicity" do
  self.use_transactional_tests = false

  FAILURE_NOW = Time.utc(2026, 12, 4, 10, 0, 0)

  {
    "Payment target creation" => :payment,
    "Order and sold-snapshot persistence" => :order,
    "operation receipt persistence" => :receipt,
    "Audit append" => :audit
  }.each do |boundary, injection|
    it "rolls back after #{boundary} fails and permits a safe retry" do
      branch, order, quote_gateway = create_itemized_draft
      key = "confirmation-failure-#{injection}"
      failing = confirm_use_case(quote_gateway:, **failure_dependencies(injection))

      expect do
        failing.call(**confirmation_input(branch, order, key: key))
      end.to raise_error("injected failure after #{boundary}")

      expect_rolled_back(order, branch, key)

      retry_result = confirm_use_case(quote_gateway:).call(
        **confirmation_input(branch, order, key: key)
      )
      expect(retry_result).to have_attributes(replayed: false)
      persisted = OrderingComposition.dependencies.order_repository.lock(order.id.to_s)
      payment = Payments::Infrastructure::Persistence::PaymentRecord.find_by!(order_id: order.id)
      expect(persisted).to have_attributes(status: "confirmed", lock_version: 2)
      expect(persisted.items).to all(be_confirmed)
      expect(payment).to have_attributes(
        target_amount: persisted.total.amount,
        currency_code: persisted.total.currency_code
      )
      expect(order_audit_events(branch, order).count).to eq(1)
      expect(confirmation_receipts(order, key).count).to eq(1)
    ensure
      cleanup(branch)
    end
  end

  private

  def failure_dependencies(injection)
    dependencies = OrderingComposition.dependencies
    case injection
    when :payment
      { payment_gateway: raising_after_call(dependencies.payment_gateway, :create_or_lock_target,
        "injected failure after Payment target creation") }
    when :order
      { order_repository: raising_after_call(dependencies.order_repository, :save,
        "injected failure after Order and sold-snapshot persistence") }
    when :receipt
      { receipt_repository: raising_after_call(dependencies.receipt_repository, :add,
        "injected failure after operation receipt persistence") }
    when :audit
      { audit_log: raising_after_call(dependencies.audit_log, :order_confirmed,
        "injected failure after Audit append") }
    end
  end

  def raising_after_call(delegate, method_name, message)
    Class.new do
      define_method(:method_missing) do |name, *arguments, **keywords, &block|
        result = delegate.public_send(name, *arguments, **keywords, &block)
        raise message if name == method_name

        result
      end
      define_method(:respond_to_missing?) { |name, include_private = false| delegate.respond_to?(name, include_private) }
    end.new
  end

  def confirm_use_case(
    quote_gateway:, order_repository: nil, payment_gateway: nil,
    receipt_repository: nil, audit_log: nil
  )
    dependencies = OrderingComposition.dependencies
    Orders::Application::UseCases::Confirm.new(
      order_repository: order_repository || dependencies.order_repository,
      quote_gateway: quote_gateway,
      payment_gateway: payment_gateway || dependencies.payment_gateway,
      receipt_repository: receipt_repository || dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: audit_log || dependencies.audit_log,
      unit_of_work: OrderingTransactionAdapter.new(isolation: :repeatable_read),
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(300),
      clock: -> { FAILURE_NOW + 1.second }
    )
  end

  def create_itemized_draft
    branch = ensure_order_branch_record(SecureRandom.uuid)
    draft = OrderingComposition.create_draft_use_case(clock: -> { FAILURE_NOW }).call(
      authorization: authorization(branch, :draft_create),
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "failure-order-create-#{SecureRandom.uuid}"
    ).order
    quote_gateway = OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new
    quote = OrderingApplicationSpecSupport.accepted_quote_result(at: FAILURE_NOW).quote.with(branch_id: branch.id.to_s)
    quote_gateway.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(quote)
    result = Orders::Application::UseCases::AddItem.new(
      order_repository: OrderingComposition.dependencies.order_repository,
      quote_gateway: quote_gateway,
      receipt_repository: OrderingComposition.dependencies.receipt_repository,
      commercial_transition_boundary: OrderingComposition.dependencies.commercial_transition_boundary,
      audit_log: OrderingComposition.dependencies.audit_log,
      unit_of_work: OrderingComposition.dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { FAILURE_NOW }
    ).call(
      authorization: authorization(branch, :item_add),
      order_id: draft.id.to_s,
      variant_id: quote.variant_id,
      selections: {},
      quantity: 1,
      note: nil,
      idempotency_key: "failure-order-add-#{SecureRandom.uuid}",
      expected_version: 0
    )
    [ branch, result.order, quote_gateway ]
  end

  def confirmation_input(branch, order, key:)
    {
      authorization: authorization(branch, :confirm),
      order_id: order.id.to_s,
      idempotency_key: key,
      expected_version: order.lock_version
    }
  end

  def expect_rolled_back(order, branch, key)
    persisted = OrderingComposition.dependencies.order_repository.lock(order.id.to_s)
    expect(persisted).to have_attributes(status: "draft", lock_version: 1)
    expect(persisted.items).to all(have_attributes(confirmed_at: nil))
    expect(Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: order.id)).to be_empty
    expect(order_audit_events(branch, order)).to be_empty
    expect(confirmation_receipts(order, key)).to be_empty
    expect(persisted.confirmation_idempotency_key).to be_nil
    expect(key).to be_present
  end

  def authorization(branch, operation)
    issue_order_command_authorization(
      operation: operation,
      actor_id: SecureRandom.uuid,
      branch: branch,
      authorized_at: FAILURE_NOW
    )
  end

  def order_audit_events(branch, order)
    Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
      organization_id: branch.brand.organization_id,
      producer_key: "orders.pos_operations",
      event_type: "orders.order.confirmed",
      target_id: order.id.to_s
    )
  end

  def confirmation_receipts(order, key)
    Orders::Infrastructure::Persistence::OrderOperationReceiptRecord.where(
      order_id: order.id,
      operation_type: "confirm",
      idempotency_key: key
    )
  end

  def cleanup(branch)
    return unless branch

    delete_order_organization_audit_events(branch.brand.organization_id)
    delete_audit_events_as_database_owner(AuditEvent.where(branch_id: branch.id))
    truncate_order_aggregates_as_database_owner
    delete_order_reference_fixture(branch.id)
  end
end
