require "rails_helper"
require_relative "../support/application_fakes"

RSpec.describe "Draft item mutations" do
  let(:now) { Time.utc(2026, 12, 4, 10, 0, 0) }
  let(:repository) { OrderingApplicationSpecSupport::InMemoryOrderRepository.new }
  let(:quotes) { OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new }
  let(:receipts) { OrderingApplicationSpecSupport::OperationReceiptRepositoryFake.new }
  let(:audit_log) { OrderingApplicationSpecSupport::AuditLogFake.new }
  let(:unit_of_work) { OrderingApplicationSpecSupport::UnitOfWorkFake.new }
  let(:order) do
    draft = Orders::Domain::Aggregates::Order.draft(
      id: OrderingApplicationSpecSupport::ORDER_ID,
      branch_id: OrderingApplicationSpecSupport::BRANCH_ID,
      created_by_actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      order_number: "AF-DRAFT-MUTATE",
      channel: "takeaway",
      total: Orders::Domain::ValueObjects::OrderTotal.new(amount: 0, currency_code: "VND"),
      creation_idempotency_key: "create-draft-mutate",
      creation_request_fingerprint: "a" * 64,
      created_at: now
    )
    terms = terms_from(OrderingApplicationSpecSupport.accepted_quote_result(at: now).quote)
    draft.add_item(
      id: "2e7d54a0-9a21-4bec-978f-032df0eb8bb9",
      terms: terms,
      quantity: 1,
      note: nil,
      expected_version: 0,
      now: now
    )
    draft
  end

  before do
    repository.seed(order)
    quotes.result = OrderingApplicationSpecSupport.accepted_quote_result(at: now + 1)
  end

  it "changes quantity only when authoritative quote evidence is unchanged" do
    result = Orders::Application::UseCases::ChangeItemQuantity.new(
      **dependencies,
      clock: -> { now + 1 }
    ).call(
      authorization: authorization(:item_update),
      order_id: order.id.to_s,
      item_id: order.items.first.id,
      quantity: 3,
      idempotency_key: "quantity-1",
      expected_version: 1
    )

    expect(result.order.total.amount).to eq(120_000)
    expect(audit_log.events.map(&:first)).to eq([ :item_quantity_changed ])
  end

  it "requires explicit reprice acceptance before adopting changed evidence" do
    changed_quote = quotes.result.quote.with(
      unit_price_amount: 50_000,
      price_version_id: "8e7d54a0-9a21-4bec-978f-032df0eb8bb9",
      evidence_fingerprint: "d" * 64
    )
    quotes.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(changed_quote)

    expect do
      Orders::Application::UseCases::ChangeItemQuantity.new(
        **dependencies,
        clock: -> { now + 1 }
      ).call(
        authorization: authorization(:item_update),
        order_id: order.id.to_s,
        item_id: order.items.first.id,
        quantity: 2,
        idempotency_key: "quantity-stale",
        expected_version: 1
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("price_version_conflict")
    }

    use_case = Orders::Application::UseCases::RepriceDraft.new(
      **dependencies,
      clock: -> { now + 2 }
    )
    input = {
      authorization: authorization(:draft_reprice),
      order_id: order.id.to_s,
      idempotency_key: "reprice-accept-1",
      expected_version: 1
    }
    result = use_case.call(**input)
    replay = use_case.call(**input)

    expect(result.order.items.first.terms.price_version_id).to eq(changed_quote.price_version_id)
    expect(result.order.total.amount).to eq(50_000)
    expect(replay).to have_attributes(replayed: true, changed_item_ids: result.changed_item_ids)
    expect(audit_log.events.map(&:first)).to eq([ :draft_repriced ])
  end

  it "removes an item through an idempotent command and returns the Draft to zero" do
    result = Orders::Application::UseCases::RemoveItem.new(
      order_repository: repository,
      receipt_repository: receipts,
      audit_log: audit_log,
      unit_of_work: unit_of_work,
      clock: -> { now + 1 }
    ).call(
      authorization: authorization(:item_remove),
      order_id: order.id.to_s,
      item_id: order.items.first.id,
      idempotency_key: "remove-1",
      expected_version: 1
    )

    expect(result.order.items).to be_empty
    expect(result.order.total.amount).to eq(0)
    expect(audit_log.events.map(&:first)).to eq([ :item_removed ])
  end

  private

  def dependencies
    {
      order_repository: repository,
      quote_gateway: quotes,
      receipt_repository: receipts,
      audit_log: audit_log,
      unit_of_work: unit_of_work
    }
  end

  def authorization(operation)
    Orders::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: operation,
      actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      organization_id: SecureRandom.uuid,
      branch_id: OrderingApplicationSpecSupport::BRANCH_ID,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      authorized_at: now
    )
  end

  def terms_from(quote)
    Orders::Domain::ValueObjects::AcceptedCommercialTerms.new(
      category_id: quote.category_id,
      category_name: quote.category_name,
      product_id: quote.product_id,
      product_name: quote.product_name,
      variant_id: quote.variant_id,
      variant_name: quote.variant_name,
      modifier_snapshot: quote.modifier_snapshot,
      price_version_id: quote.price_version_id,
      publication_decision_reference: quote.publication_decision_reference,
      unit_price_amount: quote.unit_price_amount,
      currency_code: quote.currency_code,
      menu_revision: quote.menu_revision,
      evaluated_at: quote.evaluated_at,
      accepted_at: now,
      evidence_fingerprint: quote.evidence_fingerprint
    )
  end
end
