require "rails_helper"

RSpec.describe "CreateDraft PostgreSQL persistence" do
  it "retains the database uniqueness backstop for a Branch creation key" do
    branch_id = SecureRandom.uuid
    branch = ensure_order_branch_record(branch_id)
    now = Time.utc(2026, 11, 14, 10, 0, 0)
    authorization = issue_order_command_authorization(
      operation: :draft_create,
      actor_id: SecureRandom.uuid,
      branch: branch,
      authorized_at: now
    )
    result = OrderingComposition.create_draft_use_case(clock: -> { now }).call(
      authorization: authorization,
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "order-database-uniqueness"
    )
    record = Orders::Infrastructure::Persistence::OrderRecord.find(result.order.id.to_s)
    duplicate_attributes = record.attributes.slice(
      "branch_id",
      "created_by_actor_id",
      "channel",
      "status",
      "total_amount",
      "currency_code",
      "creation_idempotency_key",
      "creation_request_fingerprint"
    ).merge("order_number" => "AF-DUPLICATE")

    expect do
      Orders::Infrastructure::Persistence::OrderRecord.transaction(requires_new: true) do
        Orders::Infrastructure::Persistence::OrderRecord.create!(duplicate_attributes)
      end
    end.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "does not collide with a legacy Branch-scoped Audit key" do
    branch_id = SecureRandom.uuid
    branch = ensure_order_branch_record(branch_id)
    key = "order-unrelated-constraint"
    AuditEvent.create!(
      branch_id: branch_id,
      actor_type: "system",
      event_type: "test.reserved_audit_identity",
      subject_type: "Order",
      subject_id: SecureRandom.uuid,
      idempotency_key: "order.created:#{key}",
      occurred_at: Time.utc(2026, 11, 14, 9, 0, 0)
    )

    now = Time.utc(2026, 11, 14, 10, 0, 0)
    authorization = issue_order_command_authorization(
      operation: :draft_create,
      actor_id: SecureRandom.uuid,
      branch: branch,
      authorized_at: now
    )
    result = OrderingComposition.create_draft_use_case(clock: -> { now }).call(
      authorization: authorization,
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: key
    )

    expect(result.order).to have_attributes(branch_id: branch_id, status: "draft")
    expect(AuditEvent.where(branch_id: branch_id).count).to eq(1)
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
        organization_id: branch.brand.organization_id,
        event_type: "orders.order.created",
        target_id: result.order.id.to_s
      ).count
    ).to eq(1)
  end
end
