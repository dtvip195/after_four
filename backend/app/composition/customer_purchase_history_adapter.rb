class CustomerPurchaseHistoryAdapter
  def call(authorization:, customer_id:, read_scope:)
    orders = OrderingComposition.customer_orders_read_query.call(
      branch_reference: Orders::Application::Contracts::BranchReference.new(
        authorization.branch_id
      ),
      customer_id:,
      read_scope:,
      limit: 100
    )
    payments = Payments::Infrastructure::Persistence::PaymentRecord
      .where(order_id: orders.map(&:id)).index_by { |payment| payment.order_id.to_s }
    orders.map do |order|
      payment = payments[order.id.to_s]
      {
        id: order.id,
        branch_id: order.branch_id,
        order_number: order.order_number,
        status: history_status(order, payment),
        gross_total_amount: order.gross_total_amount,
        loyalty_redemption_amount: order.loyalty_redemption_amount,
        paid_amount: payment&.successful_amount.to_i,
        refunded_amount: payment&.refunded_amount.to_i,
        revenue_amount: revenue_amount(order, payment),
        currency_code: order.currency_code,
        created_at: order.created_at
      }
    end
  end

  private

  def revenue_amount(order, payment)
    return 0 if order.status == "cancelled"
    return 0 unless payment && %w[fully_paid partially_refunded fully_refunded].include?(payment.funding_status)

    payment.successful_amount.to_i - payment.refunded_amount.to_i
  end

  def history_status(order, payment)
    return "cancelled" if order.status == "cancelled"
    return "pending" unless payment
    return "completed" if %w[fully_paid partially_refunded].include?(payment.funding_status)
    return "refunded" if payment.funding_status == "fully_refunded"
    "incomplete"
  end
end
