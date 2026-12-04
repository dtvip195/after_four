require "rails_helper"
require_relative "../domains/orders/application/support/application_fakes"

RSpec.describe "POS Order Audit contract" do
  let(:now) { Time.utc(2026, 12, 4, 10, 0, 0) }
  let(:branch) { ensure_order_branch_record(SecureRandom.uuid) }
  let(:dependencies) { OrderingComposition.dependencies }
  let(:quotes) { OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new }

  it "scopes deterministic Audit attempts by Order and operation while replay remains singular" do
    first = create_draft("audit-scope-create-first")
    second = create_draft("audit-scope-create-second")
    quote = accepted_quote
    shared_key = "shared-order-operation-key"

    first_add = add_item(first, quote: quote, key: shared_key)
    add_item(second, quote: quote, key: shared_key)
    replay = add_item(first, quote: quote, key: shared_key, expected_version: 0)
    change_quantity(first_add.order, quote: quote, key: shared_key)

    expect(replay.replayed).to be(true)
    events = order_audit_events.where(
      event_type: [ "orders.order.item_added", "orders.order.item_quantity_changed" ]
    )
    expect(events.count).to eq(3)
    expect(events.pluck(:idempotency_key).uniq.length).to eq(3)
    expect(events.where(event_type: "orders.order.item_added").pluck(:target_id).uniq)
      .to contain_exactly(first.id.to_s, second.id.to_s)
  end

  it "rolls Order Item, receipt, and commercial writes back when Audit append fails, then retries safely" do
    draft = create_draft("audit-failure-create")
    quote = accepted_quote
    failing_registry = Class.new do
      include Platform::AuditEvidence::Application::Ports::RegistrationRegistry

      def fetch(_producer_operation)
        nil
      end
    end.new
    failing_audit = OrderingAuditAdapter.new(registration_registry: failing_registry)
    key = "audit-failure-item-add"

    expect do
      build_add_item(audit_log: failing_audit).call(
        **add_input(draft, quote: quote, key: key, expected_version: 0)
      )
    end.to raise_error(Platform::AuditEvidence::Application::Errors::EventNotApproved)

    persisted = Orders::Infrastructure::Persistence::OrderRecord.find(draft.id.to_s)
    expect(persisted).to have_attributes(total_amount: 0, lock_version: 0)
    expect(persisted.order_item_records).to be_empty
    expect(Orders::Infrastructure::Persistence::OrderOperationReceiptRecord.where(
      order_id: draft.id.to_s,
      idempotency_key: key
    )).to be_empty
    expect(order_audit_events.where(target_id: draft.id.to_s, event_type: "orders.order.item_added")).to be_empty

    retry_result = build_add_item(audit_log: dependencies.audit_log).call(
      **add_input(draft, quote: quote, key: key, expected_version: 0)
    )
    expect(retry_result).to have_attributes(replayed: false)
    expect(order_audit_events.where(target_id: draft.id.to_s, event_type: "orders.order.item_added").count).to eq(1)
  end

  it "persists only trusted authorization provenance and complete before/after digests" do
    draft = create_draft("audit-provenance-create")
    quote = accepted_quote
    result = add_item(draft, quote: quote, key: "audit-provenance-add")
    event = order_audit_events.find_by!(
      target_id: result.order.id.to_s,
      event_type: "orders.order.item_added"
    )
    authorization = authorization(:item_add)

    expect(event).to have_attributes(
      organization_id: branch.brand.organization_id,
      actor_user_id: authorization.actor_id,
      actor_session_id: authorization.session_id,
      correlation_id: authorization.correlation_id,
      producer_key: "orders.pos_operations",
      event_version: 1,
      outcome: "succeeded"
    )
    expect(event.metadata).to include(
      "branch_reference" => branch.id.to_s,
      "capability" => "pos.orders.update",
      "authority_kind" => "owner",
      "role_assignment_reference" => authorization.role_assignment_reference,
      "assurance_reference" => authorization.assurance_reference
    )
    expect(Digest::SHA256.hexdigest(event.metadata.fetch("before_state")))
      .to eq(event.metadata.fetch("before_state_digest"))
    expect(Digest::SHA256.hexdigest(event.metadata.fetch("after_state")))
      .to eq(event.metadata.fetch("after_state_digest"))
  end

  it "rejects missing, malformed, or capability-mismatched trusted provenance" do
    valid = {
      operation: :item_add,
      actor_id: SecureRandom.uuid,
      organization_id: branch.brand.organization_id,
      branch_id: branch.id,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      capability: "pos.orders.update",
      authority_kind: :owner,
      role_assignment_reference: SecureRandom.uuid,
      employee_reference: nil,
      assurance_reference: SecureRandom.uuid,
      authorized_at: now
    }

    expect do
      Orders::Application::Contracts::CommandAuthorization.__send__(
        :issue, **valid.merge(session_id: nil)
      )
    end.to raise_error(ArgumentError, /identifiers must be UUIDs/)
    expect do
      Orders::Application::Contracts::CommandAuthorization.__send__(
        :issue, **valid.merge(role_assignment_reference: "client-role")
      )
    end.to raise_error(ArgumentError, /identifiers must be UUIDs/)
    expect do
      Orders::Application::Contracts::CommandAuthorization.__send__(
        :issue, **valid.merge(capability: "pos.orders.confirm")
      )
    end.to raise_error(ArgumentError, /capability is invalid/)
  end

  private

  def create_draft(key)
    OrderingComposition.create_draft_use_case(clock: -> { now }).call(
      authorization: authorization(:draft_create),
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: key
    ).order
  end

  def add_item(order, quote:, key:, expected_version: order.lock_version)
    build_add_item(audit_log: dependencies.audit_log).call(
      **add_input(order, quote: quote, key: key, expected_version: expected_version)
    )
  end

  def build_add_item(audit_log:)
    Orders::Application::UseCases::AddItem.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quotes,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: audit_log,
      unit_of_work: dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now }
    )
  end

  def add_input(order, quote:, key:, expected_version:)
    quotes.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(quote)
    {
      authorization: authorization(:item_add),
      order_id: order.id.to_s,
      variant_id: quote.variant_id,
      selections: {},
      quantity: 1,
      note: nil,
      idempotency_key: key,
      expected_version: expected_version
    }
  end

  def change_quantity(order, quote:, key:)
    quotes.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(quote)
    Orders::Application::UseCases::ChangeItemQuantity.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quotes,
      receipt_repository: dependencies.receipt_repository,
      repricing_acceptance_repository: dependencies.repricing_acceptance_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now }
    ).call(
      authorization: authorization(:item_update),
      order_id: order.id.to_s,
      item_id: order.items.sole.id,
      quantity: 2,
      idempotency_key: key,
      expected_version: order.lock_version
    )
  end

  def accepted_quote
    OrderingApplicationSpecSupport.accepted_quote_result(at: now).quote.with(branch_id: branch.id.to_s)
  end

  def authorization(operation)
    @authorizations ||= {}
    @authorizations[operation] ||= issue_order_command_authorization(
      operation: operation,
      actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      branch: branch,
      authorized_at: now
    )
  end

  def order_audit_events
    Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
      organization_id: branch.brand.organization_id,
      producer_key: "orders.pos_operations"
    )
  end
end
