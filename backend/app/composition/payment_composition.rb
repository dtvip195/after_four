module PaymentComposition
  module_function

  def confirm_settlement(
    method:,
    order_id:,
    actor_id:,
    amount: nil,
    currency_code: nil,
    idempotency_key:,
    authorization: nil,
    session_secret: nil,
    settlement_reference: nil,
    unit_of_work: PaymentTransactionAdapter.new,
    clock: -> { Time.current }
  )
    Payments::Application::UseCases::ConfirmSettlement.new(
      order_gateway: Orders::Infrastructure::Adapters::ActiveRecordOrderSettlementGateway.new,
      payment_repository: Payments::Infrastructure::Persistence::ActiveRecordPaymentRepository.new,
      preparation_gateway: PreparationComposition.settlement_dispatch_gateway,
      review_case_gateway: Payments::Infrastructure::Adapters::ActiveRecordReviewCaseGateway.new,
      audit_log: PaymentAuditAdapter.new,
      unit_of_work: unit_of_work,
      settlement_transition_boundary:
        Payments::Infrastructure::Persistence::PostgresqlSettlementTransitionBoundary.new,
      id_generator: -> { SecureRandom.uuid },
      clock: clock,
      cash_ledger: authorization ? CashManagementPaymentLedgerAdapter.new :
        Payments::Application::Ports::CashLedger::Null.new,
      loyalty_gateway: CustomerLoyaltyPaymentGateway.new,
      dispatch_intake_notifier: method(:enqueue_preparation_dispatch_intake)
    ).call(
      method: method,
      order_id: order_id,
      actor_id: actor_id,
      amount: amount,
      currency_code: currency_code,
      idempotency_key: idempotency_key,
      authorization: authorization,
      session_secret: session_secret,
      settlement_reference: settlement_reference
    )
  end

  def confirm_cash(**attributes)
    confirm_settlement(method: "cash", **attributes)
  end

  def confirm_bank_transfer(**attributes)
    confirm_settlement(method: "bank_transfer", **attributes)
  end

  def payment_status_query(read_scope:)
    Payments::Application::Queries::GetPaymentStatus.new(
      order_scope_resolver: Payments::Infrastructure::Adapters::OrdersOrderScopeResolver.new(
        order_query: OrderingComposition.order_read_query,
        read_scope_factory: OrderingProvidedOrderReadScopeAdapter.new(read_scope:)
      ),
      reader: Payments::Infrastructure::Persistence::ActiveRecordPaymentStatusReader.new
    )
  end

  def bank_transfer_instructions_query(read_scope:)
    Payments::Application::Queries::GetBankTransferInstructions.new(
      order_reader: Payments::Infrastructure::Adapters::OrdersBankTransferOrderReader.new(
        order_query: OrderingComposition.order_read_query,
        read_scope_factory: OrderingProvidedOrderReadScopeAdapter.new(read_scope:)
      ),
      payment_status_query: payment_status_query(read_scope:),
      beneficiary_configuration:
        Payments::Infrastructure::Adapters::ActiveRecordBankTransferBeneficiaryConfiguration.new
    )
  end

  def beneficiary_configuration_administration
    Payments::Application::UseCases::AdministerBeneficiaryConfiguration.new(
      repository:
        Payments::Infrastructure::Adapters::ActiveRecordBeneficiaryConfigurationRepository.new,
      protection: Payments::Infrastructure::Adapters::BankTransferBeneficiarySecurity.new,
      unit_of_work: Payments::Infrastructure::Persistence::ActiveRecordUnitOfWork.new
    )
  end

  def record_reconciliation_evidence(
    source_type:, order_id:, amount:, currency_code:, external_reference:,
    evidence_digest:, observed_at:, idempotency_key:, authorization:, session_secret: nil,
    clock: -> { Time.current }
  )
    Payments::Application::UseCases::RecordReconciliationEvidence.new(
      order_gateway: Orders::Infrastructure::Adapters::ActiveRecordOrderSettlementGateway.new,
      payment_repository: Payments::Infrastructure::Persistence::ActiveRecordPaymentRepository.new,
      reconciliation_repository:
        Payments::Infrastructure::Persistence::ActiveRecordReconciliationRepository.new,
      audit_log: PaymentReconciliationAuditAdapter.new,
      unit_of_work: PaymentTransactionAdapter.new,
      clock: clock,
      beneficiary_configuration:
        Payments::Infrastructure::Adapters::ActiveRecordBankTransferBeneficiaryConfiguration.new
    ).call(
      source_type: source_type,
      order_id: order_id,
      amount: amount,
      currency_code: currency_code,
      external_reference: external_reference,
      evidence_digest: evidence_digest,
      observed_at: observed_at,
      idempotency_key: idempotency_key,
      authorization: authorization,
      session_secret: session_secret
    )
  end

  def approve_reconciliation(
    case_id:, order_id:, idempotency_key:, authorization:, session_secret:,
    clock: -> { Time.current }
  )
    Payments::Application::UseCases::ApproveReconciliation.new(
      reconciliation_repository:
        Payments::Infrastructure::Persistence::ActiveRecordReconciliationRepository.new,
      audit_log: PaymentReconciliationAuditAdapter.new,
      settlement_gateway: PaymentReconciliationSettlementAdapter.new,
      unit_of_work: PaymentTransactionAdapter.new,
      clock: clock
    ).call(
      case_id: case_id,
      order_id: order_id,
      idempotency_key: idempotency_key,
      authorization: authorization,
      session_secret: session_secret
    )
  end

  def decide_reconciliation(
    decision:, reason_code:, case_id:, order_id:, idempotency_key:, authorization:,
    session_secret:, clock: -> { Time.current }
  )
    Payments::Application::UseCases::DecideReconciliation.new(
      reconciliation_repository:
        Payments::Infrastructure::Persistence::ActiveRecordReconciliationRepository.new,
      audit_log: PaymentReconciliationAuditAdapter.new,
      unit_of_work: PaymentTransactionAdapter.new,
      clock: clock
    ).call(
      decision: decision,
      reason_code: reason_code,
      case_id: case_id,
      order_id: order_id,
      idempotency_key: idempotency_key,
      authorization: authorization,
      session_secret: session_secret
    )
  end

  def request_refund(
    order_id:, amount:, idempotency_key:, authorization:, session_secret:,
    clock: -> { Time.current }
  )
    Payments::Application::UseCases::RequestRefund.new(
      order_gateway: Orders::Infrastructure::Adapters::ActiveRecordOrderSettlementGateway.new,
      payment_repository: Payments::Infrastructure::Persistence::ActiveRecordPaymentRepository.new,
      refund_repository: Payments::Infrastructure::Persistence::ActiveRecordRefundRepository.new,
      audit_log: PaymentRefundAuditAdapter.new,
      unit_of_work: PaymentTransactionAdapter.new,
      clock: clock
    ).call(
      order_id: order_id,
      amount: amount,
      idempotency_key: idempotency_key,
      authorization: authorization,
      session_secret: session_secret
    )
  end

  def approve_refund(
    refund_id:, order_id:, idempotency_key:, authorization:, session_secret:,
    clock: -> { Time.current }
  )
    Payments::Application::UseCases::ApproveRefund.new(
      refund_repository: Payments::Infrastructure::Persistence::ActiveRecordRefundRepository.new,
      audit_log: PaymentRefundAuditAdapter.new,
      unit_of_work: PaymentTransactionAdapter.new,
      clock: clock
    ).call(
      refund_id: refund_id,
      order_id: order_id,
      idempotency_key: idempotency_key,
      authorization: authorization,
      session_secret: session_secret
    )
  end

  def execute_refund(
    refund_id:, order_id:, idempotency_key:, authorization:, session_secret:,
    evidence_digest: nil, external_reference: nil, failure_reason: nil,
    clock: -> { Time.current }
  )
    Payments::Application::UseCases::ExecuteRefund.new(
      refund_repository: Payments::Infrastructure::Persistence::ActiveRecordRefundRepository.new,
      execution_gateway: PaymentRefundExecutionAdapter.new,
      audit_log: PaymentRefundAuditAdapter.new,
      unit_of_work: PaymentTransactionAdapter.new,
      clock: clock,
      cash_ledger: CashManagementPaymentLedgerAdapter.new,
      loyalty_gateway: CustomerLoyaltyPaymentGateway.new
    ).call(
      refund_id: refund_id,
      order_id: order_id,
      idempotency_key: idempotency_key,
      authorization: authorization,
      session_secret: session_secret,
      evidence_digest: evidence_digest,
      external_reference: external_reference,
      failure_reason: failure_reason
    )
  end

  def list_activity(order_id:, page_request:, authorization:, session_secret:)
    Payments::Application::Queries::ListPaymentActivity.new(
      reader: Payments::Infrastructure::Persistence::ActiveRecordPaymentActivityReadModel.new
    ).call(
      order_id: order_id,
      page_request: page_request,
      authorization: authorization,
      session_secret: session_secret
    )
  end

  def recover_operations(order_id:, authorization:, session_secret:, clock: -> { Time.current })
    Payments::Application::Queries::RecoverPaymentOperations.new(
      reader: Payments::Infrastructure::Persistence::ActiveRecordPaymentActivityReadModel.new,
      clock: clock
    ).call(
      order_id: order_id,
      authorization: authorization,
      session_secret: session_secret
    )
  end

  def enqueue_preparation_dispatch_intake
    SchedulePreparationDispatchIntakeJob.perform_later
  rescue StandardError => error
    Rails.logger.warn(
      "preparation_dispatch_intake_enqueue_failed error_class=#{error.class} message=#{error.message}"
    )
  end
end
