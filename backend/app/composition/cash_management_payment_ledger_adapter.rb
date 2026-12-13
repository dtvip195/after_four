class CashManagementPaymentLedgerAdapter
  include Payments::Application::Ports::CashLedger

  def initialize(
    use_case: CashManagement::Application::UseCases::RecordSourceMovement.new(
      repository: CashManagementComposition.repository
    )
  )
    @use_case = use_case
  end

  def record_receipt(transaction:, authorization:, payment:, attempt:, occurred_at:)
    return unless transaction

    use_case.call(
      organization_id: authorization.organization_id,
      branch_id: authorization.branch_id,
      actor_id: authorization.actor_id,
      movement_type: "customer_receipt",
      amount: attempt.confirmed_amount,
      currency_code: attempt.currency_code,
      source_type: "payment_attempt",
      source_id: attempt.id.to_s,
      authority_kind: authorization.authority_kind,
      occurred_at: occurred_at
    )
  rescue CashManagement::Domain::Errors::RuleViolation => error
    raise Payments::Domain::Errors::RuleViolation.new(error.code, error.message, details: error.details)
  end

  def record_refund(transaction:, authorization:, refund:, attempt:, occurred_at:)
    return unless transaction

    use_case.call(
      organization_id: authorization.organization_id,
      branch_id: authorization.branch_id,
      actor_id: authorization.actor_id,
      movement_type: "cash_refund",
      amount: refund.amount,
      currency_code: refund.currency_code,
      source_type: "refund_execution",
      source_id: attempt.id,
      evidence_digest: attempt.evidence_digest,
      authority_kind: authorization.authority_kind,
      occurred_at: occurred_at
    )
  rescue CashManagement::Domain::Errors::RuleViolation => error
    raise Payments::Domain::Errors::RuleViolation.new(error.code, error.message, details: error.details)
  end

  private

  attr_reader :use_case
end
