class CustomerLoyaltyPaymentGateway
  def initialize(repository: Loyalty::Infrastructure::Persistence::ActiveRecordRepository.new)
    @repository = repository
  end

  def record_earning(transaction:, order:, payment:, actor_id:, occurred_at:)
    return unless order.customer_profile_id
    customer = Customers::Infrastructure::Persistence::CustomerProfileRecord.find_by(
      id: order.customer_profile_id,
      lifecycle_status: "active"
    )
    return unless customer

    repository.earn_for_payment(
      customer: {
        id: customer.id,
        organization_id: customer.organization_id,
        brand_id: customer.brand_id,
        lifecycle_status: customer.lifecycle_status
      },
      branch_id: order.branch_id,
      actor_id: actor_id,
      payment_id: payment.id.to_s,
      paid_amount: payment.successful_amount,
      now: occurred_at
    )
  end

  def record_refund_reversal(transaction:, refund:, actor_id:, occurred_at:)
    order = Orders::Infrastructure::Persistence::OrderRecord.find_by(id: refund.order_id)
    return unless order&.customer_profile_id
    payment = Payments::Infrastructure::Persistence::PaymentRecord.find(refund.payment_id)
    repository.reverse_for_refund(
      customer_id: order.customer_profile_id,
      branch_id: refund.branch_id,
      actor_id: actor_id,
      payment_id: payment.id,
      refund_id: refund.id,
      paid_amount: payment.successful_amount,
      cumulative_refunded_amount: payment.refunded_amount,
      now: occurred_at
    )
  end

  private

  attr_reader :repository
end
