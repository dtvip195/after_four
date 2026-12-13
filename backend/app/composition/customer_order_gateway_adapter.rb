class CustomerOrderGatewayAdapter
  def associate(authorization:, order_id:, customer_id:, expected_version:, now:)
    repository = Orders::Infrastructure::Persistence::ActiveRecordOrderRepository.new
    order = repository.lock(order_id)
    ensure_scope!(authorization, order)
    outcome = order.associate_customer(
      customer_id: customer_id, expected_version: expected_version, now: now
    )
    repository.save(order)
    { order: order, replayed: outcome == :replayed }
  rescue Orders::Application::Ports::OrderRepository::NotFound
    raise Customers::Domain::Errors::RuleViolation.new("resource_not_found", "Order was not found")
  end

  def redeem(authorization:, order_id:, customer_id:, expected_version:, now:)
    repository = Orders::Infrastructure::Persistence::ActiveRecordOrderRepository.new
    order = repository.lock(order_id)
    ensure_scope!(authorization, order)
    unless order.status == "draft" && order.customer_profile_id == customer_id
      raise Loyalty::Domain::Errors::RuleViolation.new(
        "loyalty_redemption_invalid",
        "Loyalty redemption requires the identified Customer's Draft Order"
      )
    end
    redemption, replayed = yield(order)
    if replayed
      unless order.loyalty_redemption_amount == redemption.fetch(:amount_vnd)
        raise Loyalty::Domain::Errors::RuleViolation.new(
          "idempotency_conflict", "Redemption replay conflicts with the authoritative Order"
        )
      end
      return redemption.merge(order: order)
    end
    order.apply_loyalty_redemption(
      amount: redemption.fetch(:amount_vnd), expected_version: expected_version, now: now
    )
    repository.save(order)
    redemption.merge(order: order)
  rescue Orders::Application::Ports::OrderRepository::NotFound
    raise Loyalty::Domain::Errors::RuleViolation.new("resource_not_found", "Order was not found")
  rescue Orders::Domain::Errors::RuleViolation => error
    raise Loyalty::Domain::Errors::RuleViolation.new(error.code, error.message, details: error.details)
  end

  private

  def ensure_scope!(authorization, order)
    return if order.branch_id == authorization.branch_id
    raise Customers::Domain::Errors::RuleViolation.new(
      "resource_not_found", "Order is outside the authorized Branch"
    )
  end
end
