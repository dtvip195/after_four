require "rails_helper"

RSpec.describe FrontlinePrintableDocumentSourceAdapter do
  subject(:adapter) { described_class.new }

  let(:branch_id) { "11111111-1111-4111-8111-111111111111" }
  let(:order_id) { "22222222-2222-4222-8222-222222222222" }
  let(:order_item) do
    double(
      "order item",
      product_name: "Cà phê sữa",
      variant_name: "Đá",
      quantity: 2,
      unit_price_amount: 35_000,
      line_total_amount: 70_000,
      note: "Ít ngọt"
    )
  end
  let(:order) do
    double(
      "order view",
      id: order_id,
      order_number: "AF-000041",
      channel: "dine_in",
      table_reference: "Bàn B07",
      items: [ order_item ],
      total_amount: 70_000,
      currency_code: "VND"
    )
  end
  let(:payment) do
    double(
      "payment view",
      funding_status: funding_status,
      successful_amount: 70_000,
      refunded_amount: 0,
      fully_settled_at: Time.utc(2026, 12, 13, 8, 0, 0)
    )
  end
  let(:funding_status) { "fully_paid" }
  let(:read_scope) { instance_double(Orders::Application::Contracts::OrderReadScope) }
  let(:order_query) do
    double("order query", call: double("order result", found?: true, order: order))
  end

  before do
    allow(OrderingComposition).to receive(:order_read_query).and_return(order_query)
    allow(PaymentComposition).to receive(:payment_status_query).and_return(
      double("payment query", call: double("payment result", found?: true, payment: payment))
    )
  end

  it "builds a paid receipt snapshot from authoritative Order and Payment views" do
    document = adapter.fetch(
      source_kind: "customer_receipt",
      source_id: order_id,
      branch_id: branch_id,
      read_scope: read_scope
    )

    expect(document).to have_attributes(
      source_kind: "customer_receipt",
      source_id: order_id,
      source_number: "AF-000041"
    )
    expect(document.snapshot).to include(
      "document_type" => "customer_receipt",
      "order_number" => "AF-000041",
      "service_channel" => "dine_in",
      "table_reference" => "Bàn B07",
      "total_amount" => 70_000,
      "currency_code" => "VND",
      "funding_status" => "fully_paid",
      "successful_amount" => 70_000,
      "refunded_amount" => 0
    )
    expect(document.snapshot.fetch("items")).to eq([
      {
        "name" => "Cà phê sữa · Đá",
        "quantity" => 2,
        "unit_amount" => 35_000,
        "line_amount" => 70_000,
        "note" => "Ít ngọt"
      }
    ])
    expect(order_query).to have_received(:call).with(
      branch_reference: have_attributes(value: branch_id),
      order_reference: have_attributes(value: order_id),
      read_scope: read_scope
    )
    expect(PaymentComposition).to have_received(:payment_status_query).with(read_scope: read_scope)
  end

  it "conceals a receipt source outside the trusted Order read scope" do
    allow(order_query).to receive(:call).and_return(double("hidden order", found?: false))

    expect do
      adapter.fetch(
        source_kind: "customer_receipt",
        source_id: order_id,
        branch_id: branch_id,
        read_scope: read_scope
      )
    end.to raise_error(Operations::Application::Ports::PrintableDocumentSource::NotFound)
  end

  context "when the authoritative Payment is not eligible" do
    let(:funding_status) { "pending" }

    it "rejects receipt printing" do
      expect do
        adapter.fetch(
          source_kind: "customer_receipt",
          source_id: order_id,
          branch_id: branch_id,
          read_scope: read_scope
        )
      end.to raise_error(Operations::Application::Ports::PrintableDocumentSource::NotPrintable)
    end
  end
end
