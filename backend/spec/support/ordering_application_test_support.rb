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
    if order.commercial_schema_version == 1 && order.order_item_records.empty?
      return confirm_legacy_fixture_order(order:, now:, **attributes)
    end

    branch = Organization::Infrastructure::Persistence::BranchRecord.find(order.branch_id)
    authorization = issue_order_command_authorization(
      operation: :confirm,
      actor_id: attributes.fetch(:actor_id),
      branch: branch,
      authorized_at: now
    )
    dependencies = OrderingComposition.dependencies
    # This helper builds downstream test fixtures inside RSpec's ambient
    # READ COMMITTED transaction. Production confirmation deliberately rejects
    # that composition; the canonical isolation behavior has dedicated
    # nontransactional integration coverage.
    result = Orders::Application::UseCases::Confirm.new(
      order_repository: dependencies.order_repository,
      quote_gateway: dependencies.quote_gateway,
      payment_gateway: dependencies.payment_gateway,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(
        Rails.configuration.x.orders.payment_window_seconds
      ),
      clock: -> { now }
    ).call(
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
    return if brand.branches.exists?

    connection = ActiveRecord::Base.connection
    connection.execute("ALTER TABLE public.organizations DISABLE TRIGGER ALL")
    ActiveRecord::Base.transaction do
      organization.delete
      brand.delete
    end
  ensure
    connection&.execute("ALTER TABLE public.organizations ENABLE TRIGGER ALL")
  end

  def delete_order_organization_audit_events(organization_id)
    delete_organization_audit_events_as_database_owner(
      Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
        organization_id: organization_id,
        producer_key: "orders.pos_operations"
      )
    )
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
      capability: Orders::Application::Contracts::CommandAuthorization::OPERATION_CAPABILITIES.fetch(operation),
      authority_kind: :owner,
      role_assignment_reference: SecureRandom.uuid,
      employee_reference: nil,
      assurance_reference: SecureRandom.uuid,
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

  def confirm_legacy_fixture_order(order:, now:, **attributes)
    key = attributes.fetch(:idempotency_key)
    actor_id = attributes.fetch(:actor_id)
    Orders::Infrastructure::Persistence::OrderRecord.transaction do
      order.update!(
        status: "confirmed",
        confirmation_idempotency_key: key,
        confirmation_request_fingerprint: Digest::SHA256.hexdigest(
          [ "legacy-test-fixture-confirm", order.id, key ].join("\n")
        ),
        confirmed_at: now,
        payment_expires_at: now + Rails.configuration.x.orders.payment_window_seconds
      )
      AuditEvent.create!(
        branch_id: order.branch_id,
        actor_type: "user",
        actor_id: actor_id,
        event_type: "order.confirmed",
        subject_type: "Order",
        subject_id: order.id,
        idempotency_key: "order.confirmed:#{key}",
        metadata: { total_amount: order.total_amount, currency_code: order.currency_code },
        occurred_at: now,
        created_at: now
      )
    end
    order.reload
  end
end
