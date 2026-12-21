require "spec_helper"
require_relative "../../../../app/contexts/orders/domain/errors/rule_violation"
require_relative "../../../../app/contexts/orders/domain/value_objects/order_id"
require_relative "../../../../app/contexts/orders/domain/value_objects/order_number"
require_relative "../../../../app/contexts/orders/domain/value_objects/order_total"
require_relative "../../../../app/contexts/orders/domain/value_objects/service_channel"
require_relative "../../../../app/contexts/orders/domain/value_objects/payment_window"
require_relative "../../../../app/contexts/orders/domain/value_objects/accepted_commercial_terms"
require_relative "../../../../app/contexts/orders/domain/entities/order_item"
require_relative "../../../../app/contexts/orders/domain/aggregates/order"

RSpec.describe "Order item operations" do
  let(:now) { Time.utc(2026, 12, 4, 10, 0, 0) }
  let(:order) do
    Orders::Domain::Aggregates::Order.draft(
      id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid,
      created_by_actor_id: SecureRandom.uuid,
      order_number: "AF-POS2D",
      channel: "takeaway",
      total: Orders::Domain::ValueObjects::OrderTotal.new(amount: 0, currency_code: "VND"),
      creation_idempotency_key: "create-pos2d",
      creation_request_fingerprint: "a" * 64,
      created_at: now
    )
  end

  it "adds, changes, and removes Draft items using server-accepted integer prices" do
    item = order.add_item(
      id: SecureRandom.uuid,
      terms: accepted_terms(unit_price_amount: 40_000),
      quantity: 2,
      note: "less ice",
      expected_version: 0,
      now: now + 1
    )

    expect(item).to have_attributes(quantity: 2, line_total_amount: 80_000)
    expect(order.total).to have_attributes(amount: 80_000, currency_code: "VND")
    expect(order.lock_version).to eq(1)

    order.change_item_quantity(
      item_id: item.id,
      quantity: 3,
      expected_version: 1,
      now: now + 2
    )
    expect(order.total.amount).to eq(120_000)

    order.remove_item(item_id: item.id, expected_version: 2, now: now + 3)
    expect(order.items).to be_empty
    expect(order.total.amount).to eq(0)
  end

  it "aggregates the same commercial line and keeps different notes as separate lines" do
    terms = accepted_terms(unit_price_amount: 40_000)

    first = order.add_item(
      id: SecureRandom.uuid,
      terms: terms,
      quantity: 1,
      note: "ít đá",
      expected_version: 0,
      now: now + 1
    )
    merged = order.add_item(
      id: SecureRandom.uuid,
      terms: terms,
      quantity: 2,
      note: " ít đá ",
      expected_version: 1,
      now: now + 2
    )
    separate = order.add_item(
      id: SecureRandom.uuid,
      terms: terms,
      quantity: 1,
      note: "nhiều đá",
      expected_version: 2,
      now: now + 3
    )

    expect(merged.id).to eq(first.id)
    expect(order.items.map(&:id)).to eq([ first.id, separate.id ])
    expect(order.items.map(&:quantity)).to eq([ 3, 1 ])
    expect(order.total.amount).to eq(160_000)
  end

  it "rebases a stale same-line add while the Order row lock serializes the mutation" do
    terms = accepted_terms(unit_price_amount: 40_000)
    first = order.add_item(
      id: SecureRandom.uuid,
      terms: terms,
      quantity: 1,
      note: nil,
      expected_version: 0,
      now: now + 1
    )

    merged = order.add_item(
      id: SecureRandom.uuid,
      terms: terms,
      quantity: 1,
      note: nil,
      expected_version: 0,
      now: now + 2
    )

    expect(merged.id).to eq(first.id)
    expect(merged.quantity).to eq(2)
    expect(order.lock_version).to eq(2)
  end

  it "freezes accepted sold evidence at confirmation" do
    item = order.add_item(
      id: SecureRandom.uuid,
      terms: accepted_terms(unit_price_amount: 55_000),
      quantity: 1,
      note: nil,
      expected_version: 0,
      now: now + 1
    )

    outcome = order.confirm(
      idempotency_key: "confirm-pos2d",
      request_fingerprint: "b" * 64,
      expected_version: 1,
      now: now + 2,
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(300)
    )

    expect(outcome).to eq(:applied)
    expect(item.confirmed_at).to eq(now + 2)
    expect do
      order.change_item_quantity(
        item_id: item.id,
        quantity: 2,
        expected_version: 2,
        now: now + 3
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("order_not_editable")
    }
  end

  it "rejects empty confirmation and monetary overflow" do
    expect do
      order.confirm(
        idempotency_key: "confirm-empty",
        request_fingerprint: "b" * 64,
        expected_version: 0,
        now: now,
        payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(300)
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("empty_order")
    }

    expect do
      order.add_item(
        id: SecureRandom.uuid,
        terms: accepted_terms(unit_price_amount: 9_223_372_036_854_775_000),
        quantity: 2,
        note: nil,
        expected_version: 0,
        now: now
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("amount_out_of_range")
    }
  end

  def accepted_terms(unit_price_amount:)
    Orders::Domain::ValueObjects::AcceptedCommercialTerms.new(
      category_id: SecureRandom.uuid,
      category_name: "Coffee",
      product_id: SecureRandom.uuid,
      product_name: "Cold Brew",
      variant_id: SecureRandom.uuid,
      variant_name: "Regular",
      modifier_snapshot: [],
      price_version_id: SecureRandom.uuid,
      publication_decision_reference: SecureRandom.uuid,
      unit_price_amount: unit_price_amount,
      currency_code: "VND",
      menu_revision: 3,
      evaluated_at: now,
      accepted_at: now,
      evidence_fingerprint: "c" * 64
    )
  end
end
