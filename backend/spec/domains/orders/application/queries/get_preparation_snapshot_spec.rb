require "rails_helper"

RSpec.describe Orders::Application::Queries::GetPreparationSnapshot do
  let(:port) { Orders::Application::Ports::PreparationSnapshotReader }
  let(:order_id) { "11111111-1111-4111-8111-111111111111" }
  let(:branch_id) { "22222222-2222-4222-8222-222222222222" }
  let(:organization_id) { "99999999-9999-4999-8999-999999999999" }
  let(:confirmed_at) { Time.utc(2026, 12, 5, 8, 0, 0) }
  let(:item_fact) do
    port::ItemFact.new(
      source_order_item_id: "33333333-3333-4333-8333-333333333333",
      product_id: "44444444-4444-4444-8444-444444444444",
      product_name: "Cà phê sữa",
      variant_id: "55555555-5555-4555-8555-555555555555",
      variant_name: "Đá",
      modifier_snapshot: [ { "group_id" => "66666666-6666-4666-8666-666666666666", "option_ids" => [] } ],
      quantity: 2,
      note: "Mang đi",
      confirmed_at: confirmed_at,
      price_version_id: "77777777-7777-4777-8777-777777777777",
      publication_decision_reference: "PUB-001",
      quote_evidence_fingerprint: "b" * 64
    )
  end
  let(:order_fact) do
    port::OrderFact.new(
      order_id: order_id,
      branch_id: branch_id,
      order_number: "AF-PREP-001",
      status: "confirmed",
      commercial_schema_version: 2,
      confirmed_at: confirmed_at,
      lock_version: 4,
      items: [ item_fact ]
    )
  end

  it "returns one immutable confirmed snapshot without exposing the Order aggregate" do
    reader = instance_double(port, find: port::Result.found(order_fact))

    result = described_class.new(
      reader: reader,
      branch_organization_resolver: organization_resolver
    ).call(order_id: order_id)

    expect(result).to be_found
    expect(result.snapshot).to have_attributes(
      order_id: order_id,
      organization_id: organization_id,
      branch_id: branch_id,
      order_number: "AF-PREP-001",
      source_snapshot_fingerprint: match(/\A[0-9a-f]{64}\z/)
    )
    expect(result.snapshot.items).to contain_exactly(
      have_attributes(source_order_item_id: item_fact.source_order_item_id, quantity: 2)
    )
    expect(result.snapshot).to be_frozen
    expect(result.snapshot.items).to be_frozen
  end

  it "fails closed for legacy or incomplete source evidence" do
    legacy = order_fact.with(commercial_schema_version: 1)
    empty = order_fact.with(items: [])

    expect(query(port::Result.found(legacy))).to be_unsupported
    expect(query(port::Result.found(empty))).to be_unsupported
    expect(query(port::Result.found(order_fact.with(status: "draft", confirmed_at: nil)))).to be_inconsistent
  end

  it "preserves missing, unavailable, and malformed reader outcomes" do
    reference = Orders::Application::Contracts::SafeFailureReference.new(
      "88888888-8888-4888-8888-888888888888"
    )

    expect(query(port::Result.not_found)).to be_not_found
    expect(query(port::Result.unavailable(reference))).to be_unavailable
    expect(query(Object.new)).to be_inconsistent
  end

  def query(result)
    reader = instance_double(port, find: result)
    described_class.new(
      reader: reader,
      branch_organization_resolver: organization_resolver
    ).call(order_id: order_id)
  end

  def organization_resolver
    instance_double(
      Orders::Application::Ports::BranchOrganizationResolver,
      resolve: Orders::Application::Ports::BranchOrganizationResolver::Result.found(organization_id)
    )
  end
end
