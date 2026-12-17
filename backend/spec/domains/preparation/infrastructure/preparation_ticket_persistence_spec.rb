require "rails_helper"

RSpec.describe "Preparation Ticket persistence" do
  let(:now) { Time.utc(2026, 12, 5, 11, 0, 0) }

  it "persists and reloads one Ticket with one Item per source Order Item" do
    source = source_evidence
    ticket = Preparation::Domain::Aggregates::PreparationTicket.queued(
      id: SecureRandom.uuid,
      dispatch_id: source.fetch(:dispatch).id,
      order_id: source.fetch(:order).id,
      brand_id: source.fetch(:brand_id),
      branch_id: source.fetch(:order).branch_id,
      order_number: source.fetch(:order).order_number,
      order_created_at: source.fetch(:order).created_at,
      source_snapshot_fingerprint: "c" * 64,
      items: [
        {
          id: SecureRandom.uuid,
          source_order_item_id: source.fetch(:item).id,
          product_id: source.fetch(:item).product_id,
          product_name: source.fetch(:item).product_name_snapshot,
          variant_id: source.fetch(:item).variant_id,
          variant_name: source.fetch(:item).variant_name_snapshot,
          modifier_snapshot: source.fetch(:item).modifier_snapshot,
          source_confirmed_at: source.fetch(:item).confirmed_at,
          source_price_version_id: source.fetch(:item).price_version_id,
          source_publication_decision_reference: source.fetch(:item).publication_decision_reference,
          source_quote_evidence_fingerprint: source.fetch(:item).quote_evidence_fingerprint,
          quantity: source.fetch(:item).quantity,
          note: source.fetch(:item).note,
          created_at: now
        }
      ],
      accepted_at: now
    )
    repository = Preparation::Infrastructure::Persistence::ActiveRecordPreparationTicketRepository.new

    repository.add(ticket)
    loaded = repository.find_by_dispatch_id(ticket.dispatch_id)

    expect(loaded).to have_attributes(
      id: ticket.id,
      dispatch_id: ticket.dispatch_id,
      order_id: ticket.order_id,
      brand_id: ticket.brand_id,
      branch_id: ticket.branch_id,
      status: "queued",
      source_snapshot_fingerprint: "c" * 64
    )
    expect(loaded.items).to contain_exactly(
      have_attributes(
        source_order_item_id: source.fetch(:item).id,
        product_name: source.fetch(:item).product_name_snapshot,
        quantity: source.fetch(:item).quantity,
        status: "queued"
      )
    )
  end

  private

  def source_evidence
    actor_id = SecureRandom.uuid
    order = create_order_draft_record(
      actor_id: actor_id,
      branch_id: SecureRandom.uuid,
      channel: "takeaway",
      total_amount: 80_000,
      currency_code: "VND",
      idempotency_key: "prep-persist-#{SecureRandom.uuid}",
      now: now - 3
    )
    order = confirm_order_record(
      order_id: order.id,
      actor_id: actor_id,
      idempotency_key: "prep-persist-confirm-#{SecureRandom.uuid}",
      expected_version: order.lock_version,
      now: now - 2
    )
    terms = accepted_terms
    item = Orders::Infrastructure::Persistence::OrderItemRecord.create!(
      order_id: order.id,
      category_id: terms.category_id,
      category_name_snapshot: terms.category_name,
      product_id: terms.product_id,
      product_name_snapshot: terms.product_name,
      variant_id: terms.variant_id,
      variant_name_snapshot: terms.variant_name,
      modifier_snapshot: terms.modifier_snapshot,
      price_version_id: terms.price_version_id,
      publication_decision_reference: terms.publication_decision_reference,
      unit_price_amount: terms.unit_price_amount,
      quantity: 2,
      line_total_amount: terms.unit_price_amount * 2,
      currency_code: terms.currency_code,
      menu_revision: terms.menu_revision,
      quote_evaluated_at: terms.evaluated_at,
      quote_accepted_at: terms.accepted_at,
      quote_evidence_fingerprint: terms.evidence_fingerprint,
      note: "Mang đi",
      confirmed_at: now - 2,
      created_at: now - 2,
      updated_at: now - 2
    )
    payment = payment_for(order)
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.create!(
      order_id: order.id.to_s,
      payment_id: payment.id,
      branch_id: order.branch_id,
      status: "pending",
      idempotency_key: "settlement-#{SecureRandom.uuid}",
      requested_at: now - 1,
      created_at: now - 1,
      updated_at: now - 1
    )
    {
      brand_id: BrandManagement::Infrastructure::Persistence::BranchRecord.find(order.branch_id)
        .brand_id.to_s,
      order: order,
      item: item,
      dispatch: dispatch
    }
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
      evaluated_at: now - 3,
      accepted_at: now - 3,
      evidence_fingerprint: "b" * 64
    )
  end
end
