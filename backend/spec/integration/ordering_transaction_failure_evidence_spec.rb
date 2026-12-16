require "rails_helper"

RSpec.describe "Branch Audit Event failure atomicity" do
  it "rolls back draft creation and permits a complete retry" do
    branch_id = SecureRandom.uuid
    attributes = draft_attributes(branch_id:, idempotency_key: "audit-failure-draft")
    install_audit_failure!

    expect { create_order_draft_record(**attributes) }
      .to raise_error(ActiveRecord::StatementInvalid, /m03 injected audit failure/)

    expect(Orders::Infrastructure::Persistence::OrderRecord.where(branch_id: branch_id)).to be_empty
    order_ids = Orders::Infrastructure::Persistence::OrderRecord.where(branch_id: branch_id).select(:id)
    expect(Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: order_ids)).to be_empty
    expect(AuditEvent.where(branch_id: branch_id)).to be_empty

    remove_audit_failure!
    order = create_order_draft_record(**attributes)

    expect(order).to be_persisted
    expect(payment_for(order)).to be_persisted
    expect(AuditEvent.where(branch_id: branch_id, event_type: "order.created").count).to eq(1)
  ensure
    remove_audit_failure!
  end

  it "rolls back expiration and permits a complete retry" do
    _actor_id, _now, order = create_confirmed_order("audit-failure-expiration")
    deadline = order.payment_expires_at
    install_audit_failure!

    expect { expire_pending_orders(now: deadline) }
      .to raise_error(ActiveRecord::StatementInvalid, /m03 injected audit failure/)

    expect(order.reload).to have_attributes(status: "confirmed", expired_at: nil)
    expect(AuditEvent.where(event_type: "order.payment_window_expired", subject_id: order.id)).to be_empty

    remove_audit_failure!
    result = expire_pending_orders(now: deadline)

    expect(result.expired_order_ids).to contain_exactly(order.id)
    expect(order.reload).to have_attributes(status: "expired", expired_at: deadline)
    expect(AuditEvent.where(event_type: "order.payment_window_expired", subject_id: order.id).count).to eq(1)
  ensure
    remove_audit_failure!
  end

  it "rolls back a hold and permits a complete retry" do
    actor_id, now, order = create_confirmed_order("audit-failure-hold")
    expected_version = order.lock_version
    attributes = {
      order_id: order.id,
      actor_id: actor_id,
      reason: "Bank notification requires review",
      idempotency_key: "audit-failure-hold",
      expected_version: expected_version,
      now: now + 1.minute
    }
    install_audit_failure!

    expect { hold_order_record(**attributes) }
      .to raise_error(ActiveRecord::StatementInvalid, /m03 injected audit failure/)

    expect(order.reload).to have_attributes(
      status: "confirmed",
      held_at: nil,
      hold_reason: nil,
      hold_idempotency_key: nil,
      lock_version: expected_version
    )
    expect(AuditEvent.where(event_type: "order.held", subject_id: order.id)).to be_empty

    remove_audit_failure!
    result = OrderingComposition.hold_use_case.call(**attributes)

    expect(result.replayed).to be(false)
    expect(result.order).to have_attributes(status: "held", hold_reason: "Bank notification requires review")
    expect(AuditEvent.where(event_type: "order.held", subject_id: order.id).count).to eq(1)
  ensure
    remove_audit_failure!
  end

  def create_confirmed_order(suffix)
    actor_id = SecureRandom.uuid
    now = Time.utc(2026, 11, 14, 10, 0, 0)
    order = create_order_draft_record(
      **draft_attributes(branch_id: SecureRandom.uuid, idempotency_key: "create-#{suffix}", actor_id: actor_id)
    )
    confirm_order_record(
      order_id: order.id,
      actor_id: actor_id,
      idempotency_key: "confirm-#{suffix}",
      expected_version: order.lock_version,
      now: now
    )
    [ actor_id, now, order.reload ]
  end

  def draft_attributes(branch_id:, idempotency_key:, actor_id: SecureRandom.uuid)
    {
      actor_id: actor_id,
      branch_id: branch_id,
      channel: "takeaway",
      total_amount: 80_000,
      currency_code: "VND",
      idempotency_key: idempotency_key,
      now: Time.utc(2026, 11, 14, 10, 0, 0)
    }
  end

  def install_audit_failure!
    connection.execute(<<~SQL)
      CREATE FUNCTION fail_m03_audit_insert() RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION 'm03 injected audit failure';
      END;
      $$ LANGUAGE plpgsql;
      CREATE TRIGGER fail_m03_audit_insert
      BEFORE INSERT ON audit_events
      FOR EACH ROW EXECUTE FUNCTION fail_m03_audit_insert();
    SQL
  end

  def remove_audit_failure!
    connection.execute("DROP TRIGGER IF EXISTS fail_m03_audit_insert ON audit_events")
    connection.execute("DROP FUNCTION IF EXISTS fail_m03_audit_insert()")
  end

  def connection
    ActiveRecord::Base.connection
  end
end
