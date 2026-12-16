require "rails_helper"
require_relative "../support/application_fakes"

RSpec.describe Orders::Application::UseCases::Confirm do
  include OrderingApplicationSpecSupport

  let(:now) { OrderingApplicationSpecSupport::NOW }

  let(:repository) { OrderingApplicationSpecSupport::InMemoryOrderRepository.new }
  let(:quotes) { OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new }
  let(:payments) { OrderingApplicationSpecSupport::PaymentGatewayFake.new }
  let(:receipts) { OrderingApplicationSpecSupport::OperationReceiptRepositoryFake.new }
  let(:audit_log) { OrderingApplicationSpecSupport::AuditLogFake.new }
  let(:unit_of_work) { OrderingApplicationSpecSupport::UnitOfWorkFake.new }
  let(:commercial_transition_boundary) do
    OrderingApplicationSpecSupport::CommercialTransitionBoundaryFake.new
  end
  let(:authorization) do
    Orders::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: :confirm,
      actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      brand_id: SecureRandom.uuid,
      branch_id: OrderingApplicationSpecSupport::BRANCH_ID,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      capability: "pos.orders.confirm",
      authority_kind: :permission_profile,
      membership_reference: SecureRandom.uuid,
      employee_reference: nil,
      assurance_reference: SecureRandom.uuid,
      authorized_at: now
    )
  end

  before { quotes.result = OrderingApplicationSpecSupport.accepted_quote_result(at: now) }

  it "revalidates terms and atomically confirms Order, sold items, Payment, and audit" do
    order = itemized_draft
    repository.seed(order)

    result = build_use_case.call(
      authorization: authorization,
      order_id: order.id.to_s,
      idempotency_key: "confirm-1",
      expected_version: 1
    )

    expect(result).to have_attributes(replayed: false, payment_reference: "payment-1")
    expect(result.order).to have_attributes(
      status: "confirmed",
      confirmed_at: now,
      payment_expires_at: now + 300
    )
    expect(result.order.items).to all(be_confirmed)
    expect(payments.created_targets).to eq([ [ order.id.to_s, 40_000, "VND", now ] ])
    expect(repository.saves).to contain_exactly(order)
    expect(receipts.receipts).to contain_exactly(have_attributes(
      operation_type: "confirm",
      order_id: order.id.to_s,
      result_order_version: 2,
      result_item_id: nil
    ))
    expect(audit_log.events.map(&:first)).to eq([ :confirmed ])
    expect(unit_of_work.calls).to eq(1)
  end

  it "replays without requoting, recreating Payment, or re-auditing" do
    order = itemized_draft
    repository.seed(order)
    input = {
      authorization: authorization,
      order_id: order.id.to_s,
      idempotency_key: "confirm-replay",
      expected_version: 1
    }

    first = build_use_case.call(**input)
    replay = build_use_case.call(**input)

    expect(first.replayed).to be(false)
    expect(replay.replayed).to be(true)
    expect(quotes.calls.length).to eq(1)
    expect(payments.created_targets.length).to eq(1)
    expect(audit_log.events.map(&:first)).to eq([ :confirmed ])
  end

  it "rejects changed price evidence without mutating the Draft or creating Payment" do
    order = itemized_draft
    repository.seed(order)
    changed = quotes.result.quote.with(evidence_fingerprint: "d" * 64, unit_price_amount: 45_000)
    quotes.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(changed)

    expect do
      build_use_case.call(
        authorization: authorization,
        order_id: order.id.to_s,
        idempotency_key: "confirm-changed-price",
        expected_version: 1
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("price_version_conflict")
    }
    expect(order.status).to eq("draft")
    expect(payments.created_targets).to be_empty
    expect(repository.saves).to be_empty
  end

  it "rejects stale versions, empty Drafts, and changed replay input" do
    order = itemized_draft
    repository.seed(order)
    use_case = build_use_case

    expect do
      use_case.call(
        authorization: authorization,
        order_id: order.id.to_s,
        idempotency_key: "confirm-stale",
        expected_version: 0
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("concurrent_modification")
    }

    input = {
      authorization: authorization,
      order_id: order.id.to_s,
      idempotency_key: "confirm-conflict",
      expected_version: 1
    }
    use_case.call(**input)
    expect { use_case.call(**input.merge(expected_version: 2)) }
      .to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
        expect(error.code).to eq("idempotency_conflict")
      }

    empty = Orders::Domain::Aggregates::Order.draft(
      id: SecureRandom.uuid,
      branch_id: OrderingApplicationSpecSupport::BRANCH_ID,
      created_by_actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      order_number: "AF-EMPTY",
      channel: "takeaway",
      total: Orders::Domain::ValueObjects::OrderTotal.new(amount: 0, currency_code: "VND"),
      creation_idempotency_key: "empty",
      creation_request_fingerprint: "a" * 64,
      created_at: now
    )
    repository.seed(empty)
    expect do
      use_case.call(
        authorization: authorization,
        order_id: empty.id.to_s,
        idempotency_key: "confirm-empty",
        expected_version: 0
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("empty_order")
    }
  end

  it "maps a repeatable-read serialization loser to the public concurrency error" do
    conflicting_unit_of_work = Object.new
    conflicting_unit_of_work.define_singleton_method(:call) do |&|
      raise Orders::Application::Ports::UnitOfWork::Conflict, "serialization failure"
    end
    use_case = described_class.new(
      order_repository: repository,
      quote_gateway: quotes,
      payment_gateway: payments,
      receipt_repository: receipts,
      commercial_transition_boundary: commercial_transition_boundary,
      audit_log: audit_log,
      unit_of_work: conflicting_unit_of_work,
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(300),
      clock: -> { now }
    )

    expect do
      use_case.call(
        authorization: authorization,
        order_id: OrderingApplicationSpecSupport::ORDER_ID,
        idempotency_key: "confirm-serialization-loser",
        expected_version: 1
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("concurrent_modification")
    }
  end

  def itemized_draft
    order = Orders::Domain::Aggregates::Order.draft(
      id: OrderingApplicationSpecSupport::ORDER_ID,
      branch_id: OrderingApplicationSpecSupport::BRANCH_ID,
      created_by_actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      order_number: "AF-CONFIRM",
      channel: "takeaway",
      total: Orders::Domain::ValueObjects::OrderTotal.new(amount: 0, currency_code: "VND"),
      creation_idempotency_key: "create-confirm",
      creation_request_fingerprint: "a" * 64,
      created_at: now
    )
    terms = Orders::Application::CommercialQuoteSupport.terms_for(quotes.result.quote, accepted_at: now)
    order.add_item(
      id: "2e7d54a0-9a21-4bec-978f-032df0eb8bb9",
      terms: terms,
      quantity: 1,
      note: nil,
      expected_version: 0,
      now: now
    )
    order
  end

  def build_use_case
    described_class.new(
      order_repository: repository,
      quote_gateway: quotes,
      payment_gateway: payments,
      receipt_repository: receipts,
      commercial_transition_boundary: commercial_transition_boundary,
      audit_log: audit_log,
      unit_of_work: unit_of_work,
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(300),
      clock: -> { now }
    )
  end
end
