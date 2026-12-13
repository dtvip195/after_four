require "rails_helper"

RSpec.describe InventorySalesCostProjectionAdapter do
  Result = Struct.new(:fact) do
    def found? = true
  end

  RefundResult = Struct.new(:facts) do
    def found? = true
  end

  let(:branch_id) { SecureRandom.uuid }
  let(:order_id) { SecureRandom.uuid }
  let(:item_id) { SecureRandom.uuid }
  let(:other_item_id) { SecureRandom.uuid }
  let(:variant_id) { SecureRandom.uuid }
  let(:settled_at) { Time.utc(2026, 12, 13, 7) }
  let(:as_of) { Time.utc(2026, 12, 13, 12) }
  let(:order_item) { item_fact(item_id, variant_id, 100_000, 2) }
  let(:other_item) { item_fact(other_item_id, SecureRandom.uuid, 50_000, 1) }
  let(:order_fact) do
    Orders::Application::Ports::OrderReadModel::DetailFact.new(
      id: order_id, branch_id: branch_id, order_number: "SYNTH-1", channel: "dine_in",
      table_reference: "T1", status: "closed", total_amount: 150_000,
      currency_code: "VND", lock_version: 0, confirmed_at: settled_at - 60,
      payment_expires_at: nil, items: [ order_item, other_item ],
      created_at: settled_at - 120, updated_at: settled_at
    )
  end
  let(:payment_fact) do
    Payments::Application::Ports::PaymentStatusReader::Fact.new(
      id: SecureRandom.uuid,
      order_id: order_id,
      snapshot: Payments::Domain::ValueObjects::PaymentStatusSnapshot.new(
        funding_status: "partially_refunded", attempt_activity: "idle",
        target: Payments::Domain::ValueObjects::Money.new(amount: 150_000, currency_code: "VND"),
        successful_amount: 150_000, refunded_amount: 30_000, lock_version: 1
      ),
      fully_settled_at: settled_at,
      updated_at: as_of - 60
    )
  end
  let(:refund_fact) do
    Payments::Application::Ports::ManagementRefundReadModel::RefundTotal.new(
      order_id: order_id, amount: 30_000, currency_code: "VND"
    )
  end
  let(:order_reader) { instance_double(Orders::Infrastructure::Persistence::ActiveRecordOrderReadModel) }
  let(:payment_reader) { instance_double(Payments::Infrastructure::Persistence::ActiveRecordPaymentStatusReader) }
  let(:refund_reader) { instance_double(Payments::Infrastructure::Persistence::ActiveRecordManagementRefundReadModel) }
  let(:adapter) do
    described_class.new(
      order_read_model: order_reader,
      payment_status_reader: payment_reader,
      refund_read_model: refund_reader
    )
  end

  before do
    allow(order_reader).to receive(:find).and_return(Result.new(order_fact))
    allow(payment_reader).to receive(:find).and_return(Result.new(payment_fact))
    allow(refund_reader).to receive(:succeeded_totals).and_return(RefundResult.new([ refund_fact ]))
  end

  it "uses historical Order line prices, allocates succeeded refunds and counts remake sales once" do
    facts = [
      consumption_fact(recognized_at: settled_at + 60),
      consumption_fact(recognized_at: settled_at + 120)
    ]

    report = adapter.report(
      branch_id: branch_id, consumption_facts: facts, as_of: as_of, current: true
    )

    expect(report).to include(
      gross_sales_vnd: "100000.0",
      allocated_successful_refunds_vnd: "20000.0",
      net_sales_vnd: "80000.0",
      sales_assurance: "verified_internal_source"
    )
    expect(report.fetch(:product_sales).first).to include(
      catalog_variant_id: variant_id,
      source_order_item_count: 1
    )
  end

  it "fails closed when current succeeded-refund evidence diverges from Payment" do
    allow(refund_reader).to receive(:succeeded_totals).and_return(RefundResult.new([]))

    report = adapter.report(
      branch_id: branch_id,
      consumption_facts: [ consumption_fact(recognized_at: settled_at + 60) ],
      as_of: as_of,
      current: true
    )

    expect(report).to include(
      gross_sales_vnd: nil,
      net_sales_vnd: nil,
      sales_assurance: "missing_input"
    )
  end

  private

  def consumption_fact(recognized_at:)
    {
      source_order_id: order_id,
      source_order_item_id: item_id,
      catalog_variant_id: variant_id,
      sold_quantity: 2,
      recognized_at: recognized_at
    }
  end

  def item_fact(id, item_variant_id, line_total, quantity)
    Orders::Application::Ports::OrderReadModel::ItemFact.new(
      id: id, category_id: SecureRandom.uuid, category_name: "Synthetic",
      product_id: SecureRandom.uuid, product_name: "Synthetic product",
      variant_id: item_variant_id, variant_name: "Synthetic variant",
      modifier_snapshot: [], price_version_id: SecureRandom.uuid,
      publication_decision_reference: SecureRandom.uuid,
      unit_price_amount: line_total / quantity, quantity: quantity,
      line_total_amount: line_total, currency_code: "VND", menu_revision: 1,
      quote_evaluated_at: settled_at - 120, quote_accepted_at: settled_at - 120,
      quote_evidence_fingerprint: "a" * 64, note: nil, confirmed_at: settled_at - 60
    )
  end
end
