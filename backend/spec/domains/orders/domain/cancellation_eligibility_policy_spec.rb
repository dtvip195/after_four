require "rails_helper"

RSpec.describe Orders::Domain::Policies::CancellationEligibilityPolicy do
  subject(:policy) { described_class.new }

  %w[draft confirmed held expired].each do |status|
    it "allows an unpaid #{status} Order before Preparation begins" do
      decision = policy.evaluate(
        order_status: status,
        total_amount: 50_000,
        financial_state: "unpaid",
        preparation_state: "none"
      )

      expect(decision).to be_allowed
      expect(decision.reason).to be_nil
    end
  end

  it "keeps an empty Draft fail-closed because the cancelled lifecycle requires commercial value" do
    decision = policy.evaluate(
      order_status: "draft",
      total_amount: 0,
      financial_state: "unpaid",
      preparation_state: "none"
    )

    expect(decision).not_to be_allowed
    expect(decision.reason).to eq(:empty_draft)
  end

  it "requires the Refund workflow before a paid Order can leave its current state" do
    decision = policy.evaluate(
      order_status: "confirmed",
      total_amount: 50_000,
      financial_state: "paid",
      preparation_state: "none"
    )

    expect(decision).not_to be_allowed
    expect(decision.reason).to eq(:refund_required)
  end

  it "requires reconciliation before an Order with an unknown Payment outcome can be cancelled" do
    decision = policy.evaluate(
      order_status: "confirmed",
      total_amount: 50_000,
      financial_state: "unknown",
      preparation_state: "none"
    )

    expect(decision).not_to be_allowed
    expect(decision.reason).to eq(:financial_reconciliation_required)
  end

  %w[queued in_progress completed].each do |preparation_state|
    it "keeps #{preparation_state} Preparation behind its controlled recovery workflow" do
      decision = policy.evaluate(
        order_status: "confirmed",
        total_amount: 50_000,
        financial_state: "unpaid",
        preparation_state:
      )

      expect(decision).not_to be_allowed
      expect(decision.reason).to eq(:preparation_recovery_required)
    end
  end

  %w[cancelled closed].each do |status|
    it "rejects a second cancellation from #{status}" do
      decision = policy.evaluate(
        order_status: status,
        total_amount: 50_000,
        financial_state: "unpaid",
        preparation_state: "none"
      )

      expect(decision).not_to be_allowed
      expect(decision.reason).to eq(:order_not_cancellable)
    end
  end

  it "fails closed for an unknown lifecycle state" do
    decision = policy.evaluate(
      order_status: "unknown",
      total_amount: 50_000,
      financial_state: "unpaid",
      preparation_state: "none"
    )

    expect(decision).not_to be_allowed
    expect(decision.reason).to eq(:order_not_cancellable)
  end
end
