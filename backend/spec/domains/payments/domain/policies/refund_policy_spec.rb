require "spec_helper"
require_relative "../../../../../app/contexts/payments/domain/errors/rule_violation"
require_relative "../../../../../app/contexts/payments/domain/policies/refund_policy"

RSpec.describe Payments::Domain::Policies::RefundPolicy do
  it "derives the refund method from the successful settlement method" do
    expect(described_class.refund_method("cash")).to eq("cash_manual")
    expect(described_class.refund_method("bank_transfer")).to eq("bank_transfer_manual")
    expect(described_class.refund_method("card")).to eq("provider")
  end

  it "allows approval and retry transitions without reopening a succeeded refund" do
    expect(described_class.transition(status: "requested", operation: "approve")).to eq("approved")
    expect(described_class.transition(status: "approved", operation: "execution_failed")).to eq("failed")
    expect(described_class.transition(status: "failed", operation: "execution_succeeded")).to eq("succeeded")
    expect(described_class.transition(status: "approved", operation: "execution_pending"))
      .to eq("execution_pending")

    expect do
      described_class.transition(status: "succeeded", operation: "execution_failed")
    end.to raise_error(Payments::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("refund_transition_invalid")
    }
  end

  it "maps cumulative refund evidence to the Payment funding status" do
    expect(described_class.payment_status(refunded_amount: 20_000, successful_amount: 80_000))
      .to eq("partially_refunded")
    expect(described_class.payment_status(refunded_amount: 80_000, successful_amount: 80_000))
      .to eq("fully_refunded")
  end

  it "owns recovery actions and intervention state" do
    expect(described_class.recovery_actions(
      status: "requested", approval_authorized: true, execution_authorized: false
    ))
      .to eq([ "approve" ])
    expect(described_class.recovery_actions(
      status: "requested", approval_authorized: false, execution_authorized: true
    ))
      .to be_empty
    expect(described_class.recovery_actions(
      status: "failed", approval_authorized: false, execution_authorized: true
    ))
      .to eq([ "execute" ])
    expect(described_class.recovery_actions(
      status: "succeeded", approval_authorized: true, execution_authorized: true
    ))
      .to be_empty
    expect(described_class.intervention_required?("approved")).to be(true)
    expect(described_class.intervention_required?("execution_pending")).to be(true)
    expect(described_class.intervention_required?("succeeded")).to be(false)
  end
end
