require "digest"

class PaymentRefundExecutionAdapter
  include Payments::Application::Ports::RefundExecutionGateway

  Decision = Payments::Application::Ports::RefundExecutionGateway::Decision

  def decide(refund:, evidence_digest: nil, external_reference: nil, failure_reason: nil)
    return failure(failure_reason, evidence_digest, external_reference) if failure_reason

    case refund.refund_method
    when "cash_manual"
      return manual_intent if evidence_digest.nil? && external_reference.nil?

      validate_digest!(evidence_digest)
      invalid! unless external_reference.nil?
      Decision.new(
        outcome: "succeeded",
        evidence_digest: evidence_digest,
        external_reference_digest: nil,
        failure_code: nil
      )
    when "bank_transfer_manual"
      return manual_intent if evidence_digest.nil? && external_reference.nil?

      validate_digest!(evidence_digest)
      invalid! unless external_reference.is_a?(String) && external_reference.length.between?(1, 200)
      Decision.new(
        outcome: "succeeded",
        evidence_digest: evidence_digest,
        external_reference_digest: Digest::SHA256.hexdigest(external_reference),
        failure_code: nil
      )
    when "provider"
      invalid! unless evidence_digest.nil? && external_reference.nil?
      Decision.new(
        outcome: "pending",
        evidence_digest: nil,
        external_reference_digest: nil,
        failure_code: "provider_not_configured"
      )
    else
      invalid!
    end
  end

  private

  def manual_intent
    Decision.new(
      outcome: "pending",
      evidence_digest: nil,
      external_reference_digest: nil,
      failure_code: "manual_execution_pending"
    )
  end

  def failure(reason, evidence_digest, external_reference)
    unless Payments::Domain::Policies::RefundPolicy::FAILURE_REASONS.include?(reason) &&
        evidence_digest.nil? && external_reference.nil?
      invalid!
    end
    Decision.new(
      outcome: "failed",
      evidence_digest: nil,
      external_reference_digest: nil,
      failure_code: reason
    )
  end

  def validate_digest!(value)
    invalid! unless value.to_s.match?(/\A[0-9a-f]{64}\z/)
  end

  def invalid!
    raise Payments::Domain::Errors::RuleViolation.new(
      "refund_execution_evidence_invalid", "Refund execution evidence is invalid"
    )
  end
end
