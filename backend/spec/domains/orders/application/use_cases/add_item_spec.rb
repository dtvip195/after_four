require "rails_helper"
require_relative "../support/application_fakes"

RSpec.describe Orders::Application::UseCases::AddItem do
  let(:now) { Time.utc(2026, 12, 4, 10, 0, 0) }
  let(:repository) { OrderingApplicationSpecSupport::InMemoryOrderRepository.new }
  let(:quote_gateway) { OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new }
  let(:receipts) { OrderingApplicationSpecSupport::OperationReceiptRepositoryFake.new }
  let(:audit_log) { OrderingApplicationSpecSupport::AuditLogFake.new }
  let(:unit_of_work) { OrderingApplicationSpecSupport::UnitOfWorkFake.new }
  let(:commercial_transition_boundary) do
    OrderingApplicationSpecSupport::CommercialTransitionBoundaryFake.new
  end
  let(:order) do
    Orders::Domain::Aggregates::Order.draft(
      id: OrderingApplicationSpecSupport::ORDER_ID,
      branch_id: OrderingApplicationSpecSupport::BRANCH_ID,
      created_by_actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      order_number: "AF-ADD-ITEM",
      channel: "takeaway",
      total: Orders::Domain::ValueObjects::OrderTotal.new(amount: 0, currency_code: "VND"),
      creation_idempotency_key: "create-add-item",
      creation_request_fingerprint: "a" * 64,
      created_at: now
    )
  end
  let(:authorization) do
    Orders::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: :item_add,
      actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      brand_id: SecureRandom.uuid,
      branch_id: OrderingApplicationSpecSupport::BRANCH_ID,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      capability: "pos.orders.update",
      authority_kind: :permission_profile,
      membership_reference: SecureRandom.uuid,
      employee_reference: nil,
      assurance_reference: SecureRandom.uuid,
      authorized_at: now
    )
  end

  before do
    repository.seed(order)
    quote_gateway.result = OrderingApplicationSpecSupport.accepted_quote_result(at: now + 1)
  end

  it "adds an accepted server-quoted item and replays the same semantic request" do
    use_case = described_class.new(
      order_repository: repository,
      quote_gateway: quote_gateway,
      receipt_repository: receipts,
      commercial_transition_boundary: commercial_transition_boundary,
      audit_log: audit_log,
      unit_of_work: unit_of_work,
      id_generator: -> { "2e7d54a0-9a21-4bec-978f-032df0eb8bb9" },
      clock: -> { now + 1 }
    )
    input = {
      authorization: authorization,
      order_id: order.id.to_s,
      variant_id: quote_gateway.result.quote.variant_id,
      selections: {},
      quantity: 2,
      note: "less ice",
      idempotency_key: "add-item-1",
      expected_version: 0
    }

    first = use_case.call(**input)
    replay = use_case.call(**input)

    expect(first).to have_attributes(replayed: false, item_id: "2e7d54a0-9a21-4bec-978f-032df0eb8bb9")
    expect(first.order.total.amount).to eq(80_000)
    expect(replay).to have_attributes(replayed: true, item_id: first.item_id)
    expect(quote_gateway.calls.length).to eq(1)
    expect(repository.saves.length).to eq(1)
    expect(receipts.receipts.length).to eq(1)
    expect(audit_log.events.map(&:first)).to eq([ :item_added ])
  end

  it "rejects a changed request under the same idempotency key" do
    use_case = described_class.new(
      order_repository: repository,
      quote_gateway: quote_gateway,
      receipt_repository: receipts,
      commercial_transition_boundary: commercial_transition_boundary,
      audit_log: audit_log,
      unit_of_work: unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now + 1 }
    )
    base = {
      authorization: authorization,
      order_id: order.id.to_s,
      variant_id: quote_gateway.result.quote.variant_id,
      selections: {},
      quantity: 1,
      note: nil,
      idempotency_key: "add-conflict",
      expected_version: 0
    }
    use_case.call(**base)

    expect { use_case.call(**base.merge(quantity: 2)) }
      .to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
        expect(error.code).to eq("idempotency_conflict")
      }
  end

  it "merges repeated commercial lines without replaying or creating a second item" do
    use_case = described_class.new(
      order_repository: repository,
      quote_gateway: quote_gateway,
      receipt_repository: receipts,
      commercial_transition_boundary: commercial_transition_boundary,
      audit_log: audit_log,
      unit_of_work: unit_of_work,
      id_generator: [
        "2e7d54a0-9a21-4bec-978f-032df0ebbb01",
        "2e7d54a0-9a21-4bec-978f-032df0ebbb02"
      ].method(:shift),
      clock: -> { now + 1 }
    )
    base = {
      authorization: authorization,
      order_id: order.id.to_s,
      variant_id: quote_gateway.result.quote.variant_id,
      selections: {},
      quantity: 1,
      note: "ít đá",
      expected_version: 0
    }

    first = use_case.call(**base, idempotency_key: "add-line-1")
    second = use_case.call(**base.merge(idempotency_key: "add-line-2", expected_version: first.order.lock_version))

    expect(second.item_id).to eq(first.item_id)
    expect(second.order.items.size).to eq(1)
    expect(second.order.items.first.quantity).to eq(2)
    expect(second.order.total.amount).to eq(80_000)
    expect(audit_log.events.map(&:first)).to eq([ :item_added, :item_quantity_changed ])
  end

  it "keeps a different note as a separate commercial line" do
    use_case = described_class.new(
      order_repository: repository,
      quote_gateway: quote_gateway,
      receipt_repository: receipts,
      commercial_transition_boundary: commercial_transition_boundary,
      audit_log: audit_log,
      unit_of_work: unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now + 1 }
    )
    common = {
      authorization: authorization,
      order_id: order.id.to_s,
      variant_id: quote_gateway.result.quote.variant_id,
      selections: {},
      quantity: 1,
      expected_version: 0
    }

    use_case.call(**common, note: "ít đá", idempotency_key: "add-note-1")
    result = use_case.call(**common.merge(note: "nhiều đá", idempotency_key: "add-note-2", expected_version: 1))

    expect(result.order.items.size).to eq(2)
    expect(result.order.items.map(&:note)).to contain_exactly("ít đá", "nhiều đá")
  end


  [ 1.9, 1.0, "2", true, nil ].each do |invalid_quantity|
    it "rejects non-JSON-integer quantity #{invalid_quantity.inspect}" do
      use_case = described_class.new(
        order_repository: repository,
        quote_gateway: quote_gateway,
        receipt_repository: receipts,
        commercial_transition_boundary: commercial_transition_boundary,
        audit_log: audit_log,
        unit_of_work: unit_of_work,
        id_generator: -> { SecureRandom.uuid },
        clock: -> { now + 1 }
      )

      expect do
        use_case.call(
          authorization: authorization,
          order_id: order.id.to_s,
          variant_id: quote_gateway.result.quote.variant_id,
          selections: {},
          quantity: invalid_quantity,
          note: nil,
          idempotency_key: "invalid-quantity-#{invalid_quantity.inspect}",
          expected_version: 0
        )
      end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
        expect(error.code).to eq("invalid_request")
      }
    end
  end
end
