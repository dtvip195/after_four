class CustomerPurchaseHistoryAdapter
  def call(authorization:, customer_id:)
    branch_scope = Organization::Infrastructure::Persistence::BranchRecord
      .where(organization_id: authorization.organization_id)
    branch_scope = branch_scope.where(id: authorization.branch_id) unless authorization.authority_kind == :owner
    branch_ids = branch_scope.pluck(:id)
    orders = Orders::Infrastructure::Persistence::OrderRecord
      .where(customer_profile_id: customer_id, branch_id: branch_ids)
      .order(created_at: :desc, id: :desc).limit(100)
    payments = Payments::Infrastructure::Persistence::PaymentRecord
      .where(order_id: orders.map(&:id)).index_by(&:order_id)
    orders.map do |order|
      payment = payments[order.id]
      {
        id: order.id,
        branch_id: order.branch_id,
        order_number: order.order_number,
        status: history_status(order, payment),
        gross_total_amount: order.gross_total_amount,
        loyalty_redemption_amount: order.loyalty_redemption_amount,
        paid_amount: payment&.successful_amount.to_i,
        refunded_amount: payment&.refunded_amount.to_i,
        currency_code: order.currency_code,
        created_at: order.created_at
      }
    end
  end

  private

  def history_status(order, payment)
    return "cancelled" if order.status == "cancelled"
    return "pending" unless payment
    return "completed" if %w[fully_paid partially_refunded].include?(payment.funding_status)
    return "refunded" if payment.funding_status == "fully_refunded"
    "incomplete"
  end
end
