require "rails_helper"

RSpec.describe Orders::Application::UseCases::ManageOrderCancellation do
  Authorization = Orders::Application::Contracts::OperationalAuthorization
  FinancialSnapshot = Orders::Application::Ports::CancellationFinancialReader::Snapshot
  PreparationSnapshot = Orders::Application::Ports::CancellationPreparationGateway::Snapshot

  class CancellationRepositoryFake
    attr_reader :request_input, :approve_input

    def initialize(order_status: "confirmed", total_amount: 50_000)
      @order = {
        id: "11111111-1111-4111-8111-111111111111",
        branch_id: "22222222-2222-4222-8222-222222222222",
        status: order_status,
        total_amount:,
        currency_code: "VND"
      }.freeze
    end

    def lock_order(**) = @order

    def request(**input)
      @request_input = input
      { id: "33333333-3333-4333-8333-333333333333", status: "executed" }.freeze
    end

    def replay_request(**) = nil
    def find(**) = nil

    def approve(**input)
      @approve_input = input
      { id: "33333333-3333-4333-8333-333333333333", status: "executed" }.freeze
    end
  end

  class CancellationPreparationGatewayFake
    attr_reader :applied

    def initialize(state: "none")
      @snapshot = PreparationSnapshot.new(state:, ticket_id: nil, item_count: 0)
    end

    def snapshot(**) = @snapshot
    def apply(**input) = @applied = input
    def blockers(**) = []
  end

  class CancellationUnitOfWorkFake
    def call(&) = yield
  end

  class CancellationTransitionBoundaryFake
    def open(**) = "99999999-9999-4999-8999-999999999999"
    def complete(**) = true
  end

  let(:repository) { CancellationRepositoryFake.new }
  let(:preparation_gateway) { CancellationPreparationGatewayFake.new }
  let(:financial_snapshot) do
    FinancialSnapshot.new(
      state: "unpaid",
      refundable_amount: 0,
      currency_code: "VND",
      successful_refund_amount: 0,
      blockers: [].freeze
    )
  end
  let(:financial_reader) { ->(**) { financial_snapshot } }
  let(:now) { Time.utc(2026, 12, 17, 8, 0, 0) }
  let(:use_case) do
    described_class.new(
      repository:,
      financial_reader:,
      preparation_gateway:,
      cancellation_transition_boundary: CancellationTransitionBoundaryFake.new,
      unit_of_work: CancellationUnitOfWorkFake.new,
      clock: -> { now }
    )
  end
  let(:authorization) do
    authorization_for(:cancel_request)
  end
  let(:approval_authorization) do
    authorization_for(:cancel_approve)
  end

  def authorization_for(operation)
    Authorization.__send__(
      :issue,
      operation:,
      actor_id: "44444444-4444-4444-8444-444444444444",
      brand_id: "55555555-5555-4555-8555-555555555555",
      branch_id: "22222222-2222-4222-8222-222222222222",
      session_id: "66666666-6666-4666-8666-666666666666",
      correlation_id: "77777777-7777-4777-8777-777777777777",
      capability: Orders::Application::Contracts::OperationalAuthorization::CAPABILITIES.fetch(operation),
      authority_kind: :permission_profile,
      membership_reference: "88888888-8888-4888-8888-888888888888",
      employee_reference: nil,
      assurance_reference: "88888888-8888-4888-8888-888888888888",
      authorized_at: now
    )
  end

  it "executes an eligible cancellation with the trimmed reason" do
    result = use_case.request(
      authorization:,
      order_id: "11111111-1111-4111-8111-111111111111",
      reason: "  Khách đổi ý  ",
      idempotency_key: "cancel-eligible-0001"
    )

    expect(result.fetch(:status)).to eq("executed")
    expect(repository.request_input).to include(reason: "Khách đổi ý")
    expect(preparation_gateway.applied).not_to be_nil
  end

  it "rejects a paid Order before persistence mutates its state" do
    allow(financial_reader).to receive(:call).and_return(
      financial_snapshot.with(state: "paid", refundable_amount: 50_000)
    )

    expect do
      use_case.request(
        authorization:,
        order_id: "11111111-1111-4111-8111-111111111111",
        reason: "Khách đổi ý",
        idempotency_key: "cancel-paid-order-0001"
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("refund_required")
    }
    expect(repository.request_input).to be_nil
  end

  it "rejects whitespace-only reasons before opening a persistence transaction" do
    expect do
      use_case.request(
        authorization:,
        order_id: "11111111-1111-4111-8111-111111111111",
        reason: " \t\n ",
        idempotency_key: "cancel-blank-reason-0001"
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("reason_required")
    }
    expect(repository.request_input).to be_nil
  end

  it "rejects an unknown financial outcome before persistence mutates its state" do
    allow(financial_reader).to receive(:call).and_return(
      financial_snapshot.with(state: "unknown")
    )

    expect do
      use_case.request(
        authorization:,
        order_id: "11111111-1111-4111-8111-111111111111",
        reason: "Khách đổi ý",
        idempotency_key: "cancel-unknown-payment-0001"
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("financial_reconciliation_required")
    }
    expect(repository.request_input).to be_nil
  end

  it "exposes stable server-derived eligibility and public blocker codes" do
    read_authorization = authorization_for(:exception_read)

    eligible = use_case.show(
      authorization: read_authorization,
      order_id: "11111111-1111-4111-8111-111111111111"
    )
    expect(eligible.fetch(:eligibility)).to eq(cancellable: true, blocker: nil)

    allow(financial_reader).to receive(:call).and_return(
      financial_snapshot.with(state: "unknown")
    )
    unknown = use_case.show(
      authorization: read_authorization,
      order_id: "11111111-1111-4111-8111-111111111111"
    )
    expect(unknown.fetch(:eligibility)).to eq(
      cancellable: false,
      blocker: "financial_outcome_unknown"
    )
  end

  it "rejects an Order after Preparation exists" do
    prepared_gateway = CancellationPreparationGatewayFake.new(state: "queued")
    use_case = described_class.new(
      repository:,
      financial_reader:,
      preparation_gateway: prepared_gateway,
      cancellation_transition_boundary: CancellationTransitionBoundaryFake.new,
      unit_of_work: CancellationUnitOfWorkFake.new,
      clock: -> { now }
    )

    expect do
      use_case.request(
        authorization:,
        order_id: "11111111-1111-4111-8111-111111111111",
        reason: "Khách đổi ý",
        idempotency_key: "cancel-prepared-order-0001"
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("preparation_recovery_required")
    }
    expect(repository.request_input).to be_nil
  end

  it "revalidates financial and preparation safety before approving a retained legacy case" do
    allow(financial_reader).to receive(:call).and_return(
      financial_snapshot.with(state: "paid", refundable_amount: 50_000)
    )

    expect do
      use_case.approve(
        authorization: approval_authorization,
        order_id: "11111111-1111-4111-8111-111111111111",
        case_id: "33333333-3333-4333-8333-333333333333",
        idempotency_key: "approve-legacy-case-0001"
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("refund_required")
    }
    expect(repository.approve_input).to be_nil
  end
end
