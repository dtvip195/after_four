module OrderingApplicationTestSupport
  def create_order_draft_record(**attributes)
    branch = ensure_order_branch_record(attributes.fetch(:branch_id))
    return create_legacy_order_draft_record(branch:, **attributes) if attributes.key?(:total_amount)

    authorization = issue_order_command_authorization(
      operation: :draft_create,
      actor_id: attributes.fetch(:actor_id),
      branch: branch,
      authorized_at: attributes.fetch(:now)
    )
    result = OrderingComposition.create_draft_use_case(clock: -> { attributes.fetch(:now) }).call(
      authorization: authorization,
      channel: attributes.fetch(:channel),
      currency_code: attributes.fetch(:currency_code),
      idempotency_key: attributes.fetch(:idempotency_key)
    )
    order_record(result.order.id)
  end

  def ensure_order_branch_record(branch_id)
    Organization::Infrastructure::Persistence::BranchRecord.find_by(id: branch_id) ||
      create(:branch_record, id: branch_id)
  end

  def confirm_order_record(now:, **attributes)
    order = order_record(attributes.fetch(:order_id))
    branch = Organization::Infrastructure::Persistence::BranchRecord.find(order.branch_id)
    authorization = issue_order_command_authorization(
      operation: :confirm,
      actor_id: attributes.fetch(:actor_id),
      branch: branch,
      authorized_at: now
    )
    result = OrderingComposition.confirm_use_case(clock: -> { now }).call(
      authorization: authorization,
      order_id: order.id,
      idempotency_key: attributes.fetch(:idempotency_key),
      expected_version: attributes.fetch(:expected_version)
    )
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

  def truncate_order_aggregates_as_database_owner
    ActiveRecord::Base.connection.execute(
      "TRUNCATE TABLE public.outbox_events, public.orders CASCADE"
    )
  end

  def issue_order_command_authorization(operation:, actor_id:, branch:, authorized_at:)
    Orders::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: operation,
      actor_id: actor_id,
      organization_id: branch.brand.organization_id,
      branch_id: branch.id,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      authorized_at: authorized_at
    )
  end

  def create_legacy_order_draft_record(branch:, **attributes)
    now = attributes.fetch(:now)
    order = nil
    Orders::Infrastructure::Persistence::OrderRecord.transaction do
      order = Orders::Infrastructure::Persistence::OrderRecord.create!(
        branch_id: branch.id,
        created_by_actor_id: attributes.fetch(:actor_id),
        order_number: "AF-#{SecureRandom.hex(6).upcase}",
        channel: attributes.fetch(:channel),
        status: "draft",
        total_amount: attributes.fetch(:total_amount),
        currency_code: attributes.fetch(:currency_code),
        commercial_schema_version: 1,
        creation_idempotency_key: attributes.fetch(:idempotency_key),
        creation_request_fingerprint: Digest::SHA256.hexdigest([
          "after_four.order.create.v1",
          attributes.fetch(:actor_id),
          attributes.fetch(:channel),
          attributes.fetch(:total_amount),
          attributes.fetch(:currency_code)
        ].join("\n")),
        created_at: now,
        updated_at: now
      )
      Payments::Infrastructure::Persistence::PaymentRecord.create!(
        order_id: order.id,
        target_amount: order.total_amount,
        currency_code: order.currency_code,
        created_at: now,
        updated_at: now
      )
      AuditEvent.create!(
        branch_id: order.branch_id,
        actor_type: "user",
        actor_id: attributes.fetch(:actor_id),
        event_type: "order.created",
        subject_type: "Order",
        subject_id: order.id,
        idempotency_key: "order.created:#{order.creation_idempotency_key}",
        metadata: { channel: order.channel },
        occurred_at: now,
        created_at: now
      )
    end
    order
  end
end
