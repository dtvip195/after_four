require "rails_helper"

RSpec.describe "Order Item persistence" do
  let(:now) { Time.utc(2026, 12, 4, 10, 0, 0) }
  let(:repository) { Orders::Infrastructure::Persistence::ActiveRecordOrderRepository.new }

  it "persists, reloads, changes, and removes an Order-owned Draft item" do
    order = empty_order
    item = order.add_item(
      id: SecureRandom.uuid,
      terms: accepted_terms,
      quantity: 2,
      note: "less ice",
      expected_version: 0,
      now: now + 1
    )

    repository.add(order)
    loaded = repository.lock(order.id.to_s)

    expect(loaded.items.first).to have_attributes(
      id: item.id,
      quantity: 2,
      line_total_amount: 80_000,
      note: "less ice"
    )
    expect(loaded.total.amount).to eq(80_000)

    loaded.change_item_quantity(
      item_id: item.id,
      quantity: 3,
      expected_version: loaded.lock_version,
      now: now + 2
    )
    repository.save(loaded)
    expect(Orders::Infrastructure::Persistence::OrderItemRecord.find(item.id)).to have_attributes(
      quantity: 3,
      line_total_amount: 120_000
    )

    reloaded = repository.lock(order.id.to_s)
    reloaded.remove_item(
      item_id: item.id,
      expected_version: reloaded.lock_version,
      now: now + 3
    )
    repository.save(reloaded)
    expect(Orders::Infrastructure::Persistence::OrderItemRecord.where(id: item.id)).to be_empty
    expect(Orders::Infrastructure::Persistence::OrderRecord.find(order.id.to_s).total_amount).to eq(0)
  end

  private

  def empty_order
    branch_id = SecureRandom.uuid
    ensure_order_branch_record(branch_id)
    Orders::Domain::Aggregates::Order.draft(
      id: SecureRandom.uuid,
      branch_id: branch_id,
      created_by_actor_id: SecureRandom.uuid,
      order_number: "AF-PERSIST",
      channel: "takeaway",
      total: Orders::Domain::ValueObjects::OrderTotal.new(amount: 0, currency_code: "VND"),
      creation_idempotency_key: "persist-#{SecureRandom.uuid}",
      creation_request_fingerprint: "a" * 64,
      created_at: now
    )
  end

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
