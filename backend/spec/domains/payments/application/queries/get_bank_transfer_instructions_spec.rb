require "rails_helper"

RSpec.describe Payments::Application::Queries::GetBankTransferInstructions do
  let(:contracts) { Payments::Application::Contracts }
  let(:order_port) { Payments::Application::Ports::BankTransferOrderReader }
  let(:configuration_port) { Payments::Application::Ports::BankTransferBeneficiaryConfiguration }
  let(:branch_id) { "11111111-1111-4111-8111-111111111111" }
  let(:order_id) { "22222222-2222-4222-8222-222222222222" }
  let(:branch) { contracts::BranchReference.new(branch_id) }
  let(:order) { contracts::OrderReference.new(order_id) }
  let(:order_fact) do
    order_port::Fact.new(
      id: order_id,
      branch_id: branch_id,
      order_number: "AF-000123",
      status: "confirmed",
      amount: 80_000,
      currency_code: "VND"
    )
  end
  let(:payment_view) do
    contracts::PaymentStatusView.new(
      id: "33333333-3333-4333-8333-333333333333",
      order_id: order_id,
      funding_status: "unpaid",
      attempt_activity: "idle",
      target_amount: 80_000,
      successful_amount: 0,
      refunded_amount: 0,
      currency_code: "VND",
      fully_settled_at: nil,
      lock_version: 0,
      updated_at: Time.current
    )
  end
  let(:payment_query) do
    instance_double(
      Payments::Application::Queries::GetPaymentStatus,
      call: contracts::GetPaymentStatusResult.found(payment_view)
    )
  end
  let(:configuration) do
    configuration_port::Configuration.new(
      bank_name: "Test Bank",
      account_holder: "TEST BENEFICIARY",
      account_number: "000011112222",
      qr_payload: nil,
      configuration_version: 1,
      configuration_digest: "a" * 64
    )
  end

  it "returns branch-scoped approved beneficiary instructions for an unpaid Order" do
    query = build_query(configuration_result: configuration_port::Result.configured(configuration))

    result = query.call(branch_reference: branch, order_reference: order)

    expect(result).to be_found
    expect(result.instructions).to have_attributes(
      state: "ready",
      branch_id: branch_id,
      order_id: order_id,
      order_number: "AF-000123",
      amount: 80_000,
      currency_code: "VND",
      transfer_reference: "AF-000123"
    )
    expect(result.instructions.beneficiary).to have_attributes(
      bank_name: "Test Bank",
      account_holder: "TEST BENEFICIARY",
      account_number: "000011112222"
    )
  end

  it "reports the missing Owner configuration without inventing beneficiary data" do
    query = build_query(configuration_result: configuration_port::Result.unconfigured)

    result = query.call(branch_reference: branch, order_reference: order)

    expect(result).to be_found
    expect(result.instructions).to have_attributes(
      state: "configuration_required",
      beneficiary: nil,
      transfer_reference: "AF-000123"
    )
  end

  it "does not expose transfer instructions for an already settled Payment" do
    settled = payment_view.with(funding_status: "fully_paid", successful_amount: 80_000,
      fully_settled_at: Time.current)
    settled_query = instance_double(
      Payments::Application::Queries::GetPaymentStatus,
      call: contracts::GetPaymentStatusResult.found(settled)
    )
    configuration_reader = instance_double(configuration_port)
    allow(configuration_reader).to receive(:fetch)
    query = described_class.new(
      order_reader: instance_double(order_port, find: order_port::Result.found(order_fact)),
      payment_status_query: settled_query,
      beneficiary_configuration: configuration_reader
    )

    result = query.call(branch_reference: branch, order_reference: order)

    expect(result).to be_found
    expect(result.instructions).to have_attributes(
      state: "payment_already_settled",
      beneficiary: nil
    )
    expect(configuration_reader).not_to have_received(:fetch)
  end

  it "returns a safe state when a valid Order no longer accepts new instructions" do
    expired_order = order_fact.with(status: "expired")
    configuration_reader = instance_double(configuration_port)
    allow(configuration_reader).to receive(:fetch)
    query = described_class.new(
      order_reader: instance_double(order_port, find: order_port::Result.found(expired_order)),
      payment_status_query: payment_query,
      beneficiary_configuration: configuration_reader
    )

    result = query.call(branch_reference: branch, order_reference: order)

    expect(result).to be_found
    expect(result.instructions).to have_attributes(state: "order_not_eligible", beneficiary: nil)
    expect(configuration_reader).not_to have_received(:fetch)
  end

  it "fails closed on invalid configuration or inconsistent authoritative amounts" do
    invalid_configuration = build_query(configuration_result: configuration_port::Result.invalid)
    mismatched_payment = payment_view.with(target_amount: 70_000)
    inconsistent_amount = build_query(
      configuration_result: configuration_port::Result.configured(configuration),
      payment_result: contracts::GetPaymentStatusResult.found(mismatched_payment)
    )

    expect(invalid_configuration.call(branch_reference: branch, order_reference: order))
      .to be_inconsistent
    expect(inconsistent_amount.call(branch_reference: branch, order_reference: order))
      .to be_inconsistent
  end

  it "does not read payment or beneficiary data when the Order is outside the Branch" do
    order_reader = instance_double(order_port, find: order_port::Result.not_found)
    configuration_reader = instance_double(configuration_port)
    allow(configuration_reader).to receive(:fetch)
    allow(payment_query).to receive(:call)
    query = described_class.new(
      order_reader: order_reader,
      payment_status_query: payment_query,
      beneficiary_configuration: configuration_reader
    )

    result = query.call(branch_reference: branch, order_reference: order)

    expect(result).to be_not_found
    expect(payment_query).not_to have_received(:call)
    expect(configuration_reader).not_to have_received(:fetch)
  end

  private

  def build_query(configuration_result:, payment_result: contracts::GetPaymentStatusResult.found(payment_view))
    described_class.new(
      order_reader: instance_double(order_port, find: order_port::Result.found(order_fact)),
      payment_status_query: instance_double(
        Payments::Application::Queries::GetPaymentStatus,
        call: payment_result
      ),
      beneficiary_configuration: instance_double(
        configuration_port,
        fetch: configuration_result
      )
    )
  end
end
