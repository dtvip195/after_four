class CancellationFinancialSnapshotAdapter
  Snapshot = Orders::Application::Ports::CancellationFinancialReader::Snapshot

  def call(organization_id:, branch_id:, order_id:)
    payment = Payments::Infrastructure::Persistence::PaymentRecord.find_by(order_id: order_id)
    return Snapshot.new(
      state: "unpaid", refundable_amount: 0, currency_code: "VND",
      successful_refund_amount: 0, blockers: [].freeze
    ) unless payment

    blockers = []
    blockers << "payment_outcome_unknown" if payment.attempt_activity != "idle" ||
      payment.payment_attempt_records.where(status: %w[initiated pending unknown]).exists?
    blockers << "reconciliation_open" if
      Payments::Infrastructure::Persistence::ReconciliationCaseRecord.where(
        payment_id: payment.id, status: "open"
      ).exists?
    refunds = Payments::Infrastructure::Persistence::RefundRecord.where(payment_id: payment.id)
    blockers << "refund_outstanding" if refunds.where.not(status: "succeeded").exists?
    state = blockers.any? { |item| %w[payment_outcome_unknown reconciliation_open].include?(item) } ?
      "unknown" : (payment.successful_amount.positive? ? "paid" : "unpaid")
    Snapshot.new(
      state: state,
      refundable_amount: [ payment.successful_amount - payment.refunded_amount, 0 ].max,
      currency_code: payment.currency_code,
      successful_refund_amount: refunds.where(status: "succeeded").sum(:amount),
      blockers: blockers.freeze
    )
  end
end
