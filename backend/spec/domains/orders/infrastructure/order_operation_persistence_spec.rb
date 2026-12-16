require "rails_helper"
require_relative "../application/support/application_fakes"

RSpec.describe "Order operation persistence" do
  it "limits the Branch Audit adapter to the recorded Hold and Expire contract" do
    branch_audit = Orders::Infrastructure::Adapters::ActiveRecordBranchAuditLog
    human_command_methods = %i[
      order_created order_item_added order_item_quantity_changed
      order_item_removed order_draft_repriced order_confirmed
    ]

    expect(branch_audit.public_instance_methods(false)).to contain_exactly(:order_held, :order_expired)
    expect(human_command_methods).to all(satisfy { |method| !branch_audit.new.respond_to?(method) })
    expect(OrderingComposition.dependencies.audit_log).to be_a(OrderingAuditAdapter)
  end

  it "commits one item, semantic receipt, and Audit event atomically" do
    now = Time.utc(2026, 12, 4, 10, 0, 0)
    branch_id = OrderingApplicationSpecSupport::BRANCH_ID
    ensure_order_branch_record(branch_id)
    create_authorization = issue_order_command_authorization(
      operation: :draft_create,
      actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      branch: BrandManagement::Infrastructure::Persistence::BranchRecord.find(branch_id),
      authorized_at: now
    )
    create_result = OrderingComposition.create_draft_use_case(clock: -> { now }).call(
      authorization: create_authorization,
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "persistent-add-create"
    )
    authorization = issue_order_command_authorization(
      operation: :item_add,
      actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      branch: BrandManagement::Infrastructure::Persistence::BranchRecord.find(branch_id),
      authorized_at: now
    )
    quotes = OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new
    quotes.result = OrderingApplicationSpecSupport.accepted_quote_result(at: now + 1)
    use_case = Orders::Application::UseCases::AddItem.new(
      order_repository: Orders::Infrastructure::Persistence::ActiveRecordOrderRepository.new,
      quote_gateway: quotes,
      receipt_repository: Orders::Infrastructure::Persistence::ActiveRecordOperationReceiptRepository.new,
      commercial_transition_boundary: OrderingCommercialTransitionBoundaryAdapter.new,
      audit_log: OrderingAuditAdapter.new,
      unit_of_work: OrderingTransactionAdapter.new,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now + 1 }
    )

    result = use_case.call(
      authorization: authorization,
      order_id: create_result.order.id.to_s,
      variant_id: quotes.result.quote.variant_id,
      selections: {},
      quantity: 2,
      note: nil,
      idempotency_key: "persistent-add-1",
      expected_version: 0
    )

    expect(result).to have_attributes(replayed: false)
    expect(Orders::Infrastructure::Persistence::OrderItemRecord.where(order_id: result.order.id.to_s).count).to eq(1)
    expect(Orders::Infrastructure::Persistence::OrderOperationReceiptRecord.where(order_id: result.order.id.to_s).count).to eq(2)
    event = Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.find_by!(
      target_id: result.order.id.to_s,
      producer_key: "orders.pos_operations",
      event_type: "orders.order.item_added"
    )
    expect(event.metadata).to include("operation" => "item_add", "branch_reference" => branch_id)
  end
end
