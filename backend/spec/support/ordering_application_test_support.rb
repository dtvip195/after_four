module OrderingApplicationTestSupport
  def create_order_draft_record(**attributes)
    ensure_order_branch_record(attributes.fetch(:branch_id))
    result = OrderingComposition.create_draft_use_case.call(**attributes)
    order_record(result.order.id)
  end

  def ensure_order_branch_record(branch_id)
    Organization::Infrastructure::Persistence::BranchRecord.find_by(id: branch_id) ||
      create(:branch_record, id: branch_id)
  end

  def confirm_order_record(now:, **attributes)
    result = OrderingComposition.confirm_use_case(clock: -> { now }).call(**attributes)
    order_record(result.order.id)
  end

  def hold_order_record(**attributes)
    result = OrderingComposition.hold_use_case.call(**attributes)
    order_record(result.order.id)
  end

  def expire_pending_orders(now:)
    OrderingComposition.expire_pending_use_case.call(now: now)
  end

  def order_record(order_id)
    Orders::Infrastructure::Persistence::OrderRecord.find(order_id.to_s)
  end

  def payment_for(order)
    Payments::Infrastructure::Persistence::PaymentRecord.find_by!(order_id: order.id)
  end

  def preparation_dispatch_for(order)
    Preparation::Infrastructure::Persistence::DispatchRecord.find_by(order_id: order.id)
  end

  def delete_order_reference_fixture(branch_id)
    branch = Organization::Infrastructure::Persistence::BranchRecord.find_by(id: branch_id)
    return unless branch

    brand = branch.brand
    organization = brand.organization
    branch.delete
    brand.delete unless brand.branches.exists?
    organization.delete unless organization.brands.exists?
  end
end
