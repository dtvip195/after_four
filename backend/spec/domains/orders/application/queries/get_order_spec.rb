require "rails_helper"

RSpec.describe Orders::Application::Queries::GetOrder do
  let(:contracts) { Orders::Application::Contracts }
  let(:port) { Orders::Application::Ports::OrderReadModel }
  let(:branch_id) { "11111111-1111-4111-8111-111111111111" }
  let(:order_id) { "22222222-2222-4222-8222-222222222222" }
  let(:branch) { contracts::BranchReference.new(branch_id) }
  let(:order) { contracts::OrderReference.new(order_id) }
  let(:read_scope) do
    contracts::OrderReadScope.__send__(:issue, mode: :all, branch_id:)
  end

  it "returns an exact Branch-scoped Order view" do
    item = port::ItemFact.new(
      id: "44444444-4444-4444-8444-444444444444",
      category_id: "55555555-5555-4555-8555-555555555555", category_name: "Coffee",
      product_id: "66666666-6666-4666-8666-666666666666", product_name: "Cà phê sữa",
      variant_id: "77777777-7777-4777-8777-777777777777", variant_name: "M",
      modifier_snapshot: [], price_version_id: "88888888-8888-4888-8888-888888888888",
      publication_decision_reference: "price-publication-1", unit_price_amount: 40_000,
      quantity: 2, line_total_amount: 80_000, currency_code: "VND", menu_revision: 3,
      quote_evaluated_at: Time.current, quote_accepted_at: Time.current,
      quote_evidence_fingerprint: "a" * 64, note: nil, confirmed_at: nil
    )
    fact = port::DetailFact.new(
      id: order_id, branch_id: branch_id, order_number: "AF-ORDER", channel: "takeaway",
      status: "draft", total_amount: 80_000, currency_code: "VND", lock_version: 0,
      confirmed_at: nil, payment_expires_at: nil, items: [ item ],
      created_at: Time.current, updated_at: Time.current
    )
    reader = instance_double(port)
    allow(reader).to receive(:find).and_return(port::FindResult.found(fact))

    result = described_class.new(reader: reader).call(
      branch_reference: branch, order_reference: order, read_scope:
    )

    expect(result).to be_found
    expect(result.order).to have_attributes(
      id: order_id, branch_id: branch_id, status: "draft", lock_version: 0,
      confirmed_at: nil, payment_expires_at: nil
    )
    expect(result.order.items).to contain_exactly(have_attributes(
      id: item.id, product_name: "Cà phê sữa", quantity: 2, line_total_amount: 80_000
    ))
  end

  it "preserves not-found non-disclosure and rejects cross-type values" do
    reader = instance_double(port)
    allow(reader).to receive(:find).and_return(port::FindResult.not_found)
    query = described_class.new(reader: reader)

    expect(query.call(branch_reference: branch, order_reference: order, read_scope:)).to be_not_found
    expect(query.call(branch_reference: order, order_reference: branch, read_scope:)).to be_invalid
    expect(query.call(branch_reference: branch, order_reference: order, read_scope: Object.new)).to be_invalid
  end

  it "fails closed when completed evidence names another Order or Branch" do
    fact = port::DetailFact.new(
      id: "33333333-3333-4333-8333-333333333333", branch_id: branch_id,
      order_number: "AF-OTHER", channel: "takeaway", status: "draft", total_amount: 80_000,
      currency_code: "VND", lock_version: 0, confirmed_at: nil, payment_expires_at: nil,
      items: [], created_at: Time.current, updated_at: Time.current
    )
    reader = instance_double(port)
    allow(reader).to receive(:find).and_return(port::FindResult.found(fact))

    expect(
      described_class.new(reader: reader).call(
        branch_reference: branch, order_reference: order, read_scope:
      )
    ).to be_inconsistent
  end
end
