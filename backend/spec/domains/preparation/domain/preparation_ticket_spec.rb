require "spec_helper"
require_relative "../../../../app/contexts/preparation/domain/errors/rule_violation"
require_relative "../../../../app/contexts/preparation/domain/entities/preparation_item"
require_relative "../../../../app/contexts/preparation/domain/aggregates/preparation_ticket"

RSpec.describe Preparation::Domain::Aggregates::PreparationTicket do
  let(:accepted_at) { Time.utc(2026, 12, 5, 9, 0, 0) }
  let(:ticket_id) { "10000000-0000-4000-8000-000000000001" }
  let(:source_item_id) { "20000000-0000-4000-8000-000000000001" }
  let(:item_id) { "30000000-0000-4000-8000-000000000001" }
  let(:item_snapshot) do
    {
      id: item_id,
      source_order_item_id: source_item_id,
      product_id: "40000000-0000-4000-8000-000000000001",
      product_name: "Cà phê sữa",
      variant_id: "50000000-0000-4000-8000-000000000001",
      variant_name: "Đá",
      modifier_snapshot: [ { "group_name" => "Đường", "option_names" => [ "Ít" ] } ],
      source_confirmed_at: accepted_at - 1.minute,
      source_price_version_id: "a0000000-0000-4000-8000-000000000001",
      source_publication_decision_reference: "b0000000-0000-4000-8000-000000000001",
      source_quote_evidence_fingerprint: "c" * 64,
      quantity: 2,
      note: "Mang đi",
      created_at: accepted_at
    }
  end
  let(:ticket_attributes) do
    {
      id: ticket_id,
      dispatch_id: "60000000-0000-4000-8000-000000000001",
      order_id: "70000000-0000-4000-8000-000000000001",
      organization_id: "80000000-0000-4000-8000-000000000001",
      branch_id: "90000000-0000-4000-8000-000000000001",
      order_number: "AF-PREP-001",
      source_snapshot_fingerprint: "a" * 64,
      items: [ item_snapshot ],
      accepted_at: accepted_at
    }
  end

  it "creates one queued Item per distinct immutable source Order Item" do
    ticket = described_class.queued(**ticket_attributes)

    expect(ticket).to have_attributes(
      id: ticket_id,
      status: "queued",
      lock_version: 0,
      started_at: nil,
      completed_at: nil,
      accepted_at: accepted_at
    )
    expect(ticket.items).to contain_exactly(
      have_attributes(
        id: item_id,
        source_order_item_id: source_item_id,
        status: "queued",
        quantity: 2,
        started_at: nil,
        completed_at: nil
      )
    )
    expect(ticket.items).to be_frozen
  end

  it "rejects empty and duplicate source Item evidence" do
    expect { described_class.queued(**ticket_attributes.merge(items: [])) }
      .to raise_error(ArgumentError, "Preparation Ticket requires at least one Item")

    expect do
      described_class.queued(**ticket_attributes.merge(items: [ item_snapshot, item_snapshot.merge(id: SecureRandom.uuid) ]))
    end.to raise_error(ArgumentError, "Preparation Ticket source Order Items must be unique")
  end

  it "rejects malformed immutable snapshot evidence" do
    expect do
      described_class.queued(**ticket_attributes.merge(source_snapshot_fingerprint: "not-a-digest"))
    end.to raise_error(ArgumentError, "Preparation Ticket source fingerprint is invalid")

    expect do
      described_class.queued(**ticket_attributes.merge(items: [ item_snapshot.merge(quantity: 0) ]))
    end.to raise_error(ArgumentError, "Preparation Item quantity must be positive")
  end
end
