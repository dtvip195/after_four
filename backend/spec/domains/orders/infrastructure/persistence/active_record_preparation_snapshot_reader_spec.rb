require "rails_helper"

RSpec.describe Orders::Infrastructure::Persistence::ActiveRecordPreparationSnapshotReader do
  let(:now) { Time.utc(2026, 12, 5, 10, 0, 0) }

  it "projects the narrow immutable Order Item evidence in stable source order" do
    order = Orders::Domain::Aggregates::Order.draft(
      id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid,
      created_by_actor_id: SecureRandom.uuid,
      order_number: "AF-SNAPSHOT",
      channel: "takeaway",
      total: Orders::Domain::ValueObjects::OrderTotal.new(amount: 0, currency_code: "VND"),
      creation_idempotency_key: "snapshot-#{SecureRandom.uuid}",
      creation_request_fingerprint: "a" * 64,
      created_at: now
    )
    ensure_order_branch_record(order.branch_id)
    item = order.add_item(
      id: SecureRandom.uuid,
      terms: accepted_terms,
      quantity: 2,
      note: "Mang đi",
      expected_version: 0,
      now: now + 1
    )
    Orders::Infrastructure::Persistence::ActiveRecordOrderRepository.new.add(order)

    result = described_class.new.find(order_id: order.id.to_s)

    expect(result).to be_found
    expect(result.fact).to have_attributes(
      order_id: order.id.to_s,
      branch_id: order.branch_id,
      order_number: "AF-SNAPSHOT",
      commercial_schema_version: 2,
      items: contain_exactly(
        have_attributes(
          source_order_item_id: item.id,
          product_id: item.terms.product_id,
          variant_id: item.terms.variant_id,
          quantity: 2,
          note: "Mang đi"
        )
      )
    )
  end

  it "returns not found without leaking another persistence graph" do
    expect(described_class.new.find(order_id: SecureRandom.uuid)).to be_not_found
  end

  private

  def accepted_terms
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
      unit_price_amount: 40_000,
      currency_code: "VND",
      menu_revision: 1,
      evaluated_at: now,
      accepted_at: now,
      evidence_fingerprint: "b" * 64
    )
  end
end
