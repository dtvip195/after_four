require "rails_helper"
require_relative "../application/support/application_fakes"

RSpec.describe "Order operation persistence" do
  it "commits one item, semantic receipt, and Audit event atomically" do
    now = Time.utc(2026, 12, 4, 10, 0, 0)
    branch_id = OrderingApplicationSpecSupport::BRANCH_ID
    ensure_order_branch_record(branch_id)
    create_authorization = issue_order_command_authorization(
      operation: :draft_create,
      actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      branch: Organization::Infrastructure::Persistence::BranchRecord.find(branch_id),
      authorized_at: now
    )
    create_result = OrderingComposition.create_draft_use_case(clock: -> { now }).call(
      authorization: create_authorization,
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "persistent-add-create"
    )
    authorization = Orders::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: :item_add,
      actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      organization_id: SecureRandom.uuid,
      branch_id: branch_id,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      capability: "pos.orders.update",
      authority_kind: :owner,
      role_assignment_reference: SecureRandom.uuid,
      employee_reference: nil,
      assurance_reference: SecureRandom.uuid,
      authorized_at: now
    )
    quotes = OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new
    quotes.result = OrderingApplicationSpecSupport.accepted_quote_result(at: now + 1)
    use_case = Orders::Application::UseCases::AddItem.new(
      order_repository: Orders::Infrastructure::Persistence::ActiveRecordOrderRepository.new,
      quote_gateway: quotes,
      receipt_repository: Orders::Infrastructure::Persistence::ActiveRecordOperationReceiptRepository.new,
      audit_log: Orders::Infrastructure::Adapters::ActiveRecordAuditLog.new,
      unit_of_work: Orders::Infrastructure::Persistence::ActiveRecordUnitOfWork.new,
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
    expect(Orders::Infrastructure::Persistence::OrderOperationReceiptRecord.where(order_id: result.order.id.to_s).count).to eq(1)
    expect(AuditEvent.where(subject_id: result.order.id.to_s, event_type: "order.item_added").count).to eq(1)
  end
end
