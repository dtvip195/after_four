require "rails_helper"

RSpec.describe Preparation::Application::Queries::GetPreparationTicket do
  let(:branch_reference) do
    Preparation::Application::Contracts::BranchReference.new("11111111-1111-4111-8111-111111111111")
  end
  let(:ticket_reference) do
    Preparation::Application::Contracts::PreparationTicketReference.new(
      "22222222-2222-4222-8222-222222222222"
    )
  end
  let(:reader) { instance_double(Preparation::Application::Ports::PreparationTicketReadModel) }
  let(:visibility_scope) do
    Preparation::Application::Contracts::OrderVisibilityScope.new(
      mode: :all,
      branch_id: branch_reference.value
    )
  end
  subject(:query) { described_class.new(reader: reader) }

  it "maps exact immutable preparation instructions and lifecycle facts" do
    time = Time.utc(2026, 12, 5, 9, 0, 0)
    item = Preparation::Application::Ports::PreparationTicketReadModel::ItemFact.new(
      id: "33333333-3333-4333-8333-333333333333",
      product_name: "Cold Brew",
      variant_name: "Regular",
      modifier_snapshot: [ { "name" => "No ice" } ],
      quantity: 2,
      note: "Mang đi",
      status: "queued",
      started_at: nil,
      completed_at: nil,
      created_at: time,
      updated_at: time
    )
    fact = Preparation::Application::Ports::PreparationTicketReadModel::DetailFact.new(
      id: ticket_reference.value,
      branch_id: branch_reference.value,
      order_id: "44444444-4444-4444-8444-444444444444",
      order_number: "AF-PREP-0001",
      status: "queued",
      accepted_at: time,
      started_at: nil,
      completed_at: nil,
      lock_version: 0,
      created_at: time,
      updated_at: time,
      items: [ item ]
    )
    allow(reader).to receive(:find).and_return(
      Preparation::Application::Ports::PreparationTicketReadModel::FindResult.found(fact)
    )

    result = query.call(
      branch_reference: branch_reference,
      ticket_reference: ticket_reference,
      visibility_scope:
    )

    expect(result).to be_found
    expect(result.ticket).to have_attributes(
      id: ticket_reference.value,
      branch_id: branch_reference.value,
      order_number: "AF-PREP-0001",
      lock_version: 0
    )
    expect(result.ticket.items).to contain_exactly(
      have_attributes(product_name: "Cold Brew", quantity: 2, modifier_snapshot: [ { "name" => "No ice" } ])
    )
  end

  it "conceals absence and rejects malformed or cross-Branch facts" do
    allow(reader).to receive(:find).and_return(
      Preparation::Application::Ports::PreparationTicketReadModel::FindResult.not_found
    )
    expect(query.call(
      branch_reference: branch_reference,
      ticket_reference: ticket_reference,
      visibility_scope:
    )).to be_not_found

    allow(reader).to receive(:find).and_return(
      Preparation::Application::Ports::PreparationTicketReadModel::FindResult.found(Object.new)
    )
    expect(query.call(
      branch_reference: branch_reference,
      ticket_reference: ticket_reference,
      visibility_scope:
    )).to be_inconsistent
  end
end
