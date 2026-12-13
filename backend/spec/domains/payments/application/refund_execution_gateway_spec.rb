require "spec_helper"
require_relative "../../../../app/contexts/payments/domain/errors/rule_violation"
require_relative "../../../../app/contexts/payments/domain/policies/refund_policy"
require_relative "../../../../app/contexts/payments/application/ports/refund_repository"
require_relative "../../../../app/contexts/payments/application/ports/refund_execution_gateway"
require_relative "../../../../app/composition/payment_refund_execution_adapter"

RSpec.describe PaymentRefundExecutionAdapter do
  def refund(method)
    Payments::Application::Ports::RefundRepository::Refund.new(
      id: SecureRandom.uuid,
      organization_id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid,
      order_id: SecureRandom.uuid,
      payment_id: SecureRandom.uuid,
      amount: 10_000,
      currency_code: "VND",
      refund_method: method,
      status: "approved",
      requested_by_actor_id: SecureRandom.uuid,
      requested_at: Time.now.utc,
      approved_at: Time.now.utc,
      succeeded_at: nil,
      latest_failure_code: nil,
      execution_attempts: []
    )
  end

  it "derives manual cash and bank success only from method-specific evidence" do
    digest = Digest::SHA256.hexdigest("refund evidence")

    cash = described_class.new.decide(refund: refund("cash_manual"), evidence_digest: digest)
    expect(cash).to have_attributes(
      outcome: "succeeded",
      evidence_digest: digest,
      external_reference_digest: nil,
      failure_code: nil
    )

    bank = described_class.new.decide(
      refund: refund("bank_transfer_manual"),
      evidence_digest: digest,
      external_reference: "bank-refund-reference"
    )
    expect(bank).to have_attributes(
      outcome: "succeeded",
      external_reference_digest: Digest::SHA256.hexdigest("bank-refund-reference")
    )
  end

  it "keeps an unconfigured provider execution pending" do
    decision = described_class.new.decide(refund: refund("provider"))

    expect(decision).to have_attributes(
      outcome: "pending",
      evidence_digest: nil,
      external_reference_digest: nil,
      failure_code: "provider_not_configured"
    )
  end

  it "persists manual execution intent before accepting payout evidence" do
    cash = described_class.new.decide(refund: refund("cash_manual"))
    bank = described_class.new.decide(refund: refund("bank_transfer_manual"))

    expect(cash).to have_attributes(
      outcome: "pending",
      evidence_digest: nil,
      external_reference_digest: nil,
      failure_code: "manual_execution_pending"
    )
    expect(bank).to have_attributes(
      outcome: "pending",
      evidence_digest: nil,
      external_reference_digest: nil,
      failure_code: "manual_execution_pending"
    )
  end

  it "records only a bounded failure reason and rejects incomplete success evidence" do
    failed = described_class.new.decide(
      refund: refund("cash_manual"),
      failure_reason: "manual_payout_interrupted"
    )
    expect(failed).to have_attributes(outcome: "failed", failure_code: "manual_payout_interrupted")

    expect do
      described_class.new.decide(refund: refund("bank_transfer_manual"), evidence_digest: "0" * 64)
    end.to raise_error(Payments::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("refund_execution_evidence_invalid")
    }
  end
end
