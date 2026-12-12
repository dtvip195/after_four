require "spec_helper"
require_relative "../../../../../app/contexts/payments/domain/policies/reconciliation_policy"

RSpec.describe Payments::Domain::Policies::ReconciliationPolicy do
  it "keeps claims non-settling and classifies bank evidence against the exact target" do
    common = {
      currency_code: "VND",
      target_amount: 120_000,
      target_currency_code: "VND"
    }

    expect(described_class.classify(**common, source_type: "customer_claim", amount: 120_000))
      .to eq("claim_only")
    expect(described_class.classify(**common, source_type: "bank_observation", amount: 100_000))
      .to eq("underpayment")
    expect(described_class.classify(**common, source_type: "bank_observation", amount: 120_000))
      .to eq("exact")
    expect(described_class.classify(**common, source_type: "bank_observation", amount: 130_000))
      .to eq("overpayment")
  end

  it "prioritizes conflicting and duplicate bank references over amount classification" do
    common = {
      source_type: "bank_observation",
      amount: 120_000,
      currency_code: "VND",
      target_amount: 120_000,
      target_currency_code: "VND"
    }

    expect(described_class.classify(**common, duplicate_reference: true)).to eq("duplicate")
    expect(
      described_class.classify(
        **common,
        duplicate_reference: true,
        conflicting_reference: true
      )
    ).to eq("conflict")
    expect(described_class.classify(**common, currency_code: "USD")).to eq("conflict")
  end

  it "allows settlement only from exact bank-origin evidence" do
    expect(
      described_class.settlement_eligible?(source_type: "bank_observation", classification: "exact")
    ).to be(true)
    expect(
      described_class.settlement_eligible?(source_type: "customer_claim", classification: "exact")
    ).to be(false)
    expect(
      described_class.settlement_eligible?(
        source_type: "bank_observation", classification: "overpayment"
      )
    ).to be(false)
  end

  it "owns recovery transitions, actions, and intervention state" do
    expect(described_class.transition(status: "open", decision: "rejected")).to eq("rejected")
    expect(described_class.transition(status: "rejected", decision: "reopened")).to eq("open")
    expect(
      described_class.recovery_actions(
        status: "open", source_type: "bank_observation", classification: "exact"
      )
    ).to eq(%w[approve reject])
    expect(
      described_class.recovery_actions(
        status: "open", source_type: "customer_claim", classification: "claim_only"
      )
    ).to eq([ "reject" ])
    expect(described_class.recovery_actions(
      status: "rejected", source_type: "customer_claim", classification: "claim_only"
    )).to eq([ "reopen" ])
    expect(described_class.intervention_required?("approved")).to be(false)

    expect do
      described_class.transition(status: "approved", decision: "reopened")
    end.to raise_error(Payments::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("reconciliation_transition_invalid")
    }
  end
end
