class PaymentReconciliationSettlementAdapter
  include Payments::Application::Ports::ReconciliationSettlementGateway

  def confirm(
    transaction:, reconciliation_case:, authorization:, idempotency_key:, session_secret:, clock:
  )
    settlement_authorization = Payments::Application::Contracts::SettlementAuthorization.__send__(
      :issue,
      actor_id: authorization.actor_id,
      organization_id: authorization.organization_id,
      branch_id: authorization.branch_id,
      session_id: authorization.session_id,
      correlation_id: authorization.correlation_id,
      capability: authorization.capability,
      authority_kind: authorization.authority_kind,
      role_assignment_reference: authorization.role_assignment_reference,
      employee_reference: authorization.employee_reference,
      assurance_reference: authorization.assurance_reference,
      authorized_at: authorization.authorized_at
    )
    PaymentComposition.confirm_bank_transfer(
      order_id: reconciliation_case.order_id,
      actor_id: authorization.actor_id,
      amount: reconciliation_case.evidence.amount,
      currency_code: reconciliation_case.evidence.currency_code,
      idempotency_key: "bank-reconciliation-#{idempotency_key}",
      authorization: settlement_authorization,
      session_secret: session_secret,
      settlement_reference: reconciliation_case.id,
      unit_of_work: PaymentTransactionAdapter.new(context: transaction),
      clock: clock
    )
  end
end
