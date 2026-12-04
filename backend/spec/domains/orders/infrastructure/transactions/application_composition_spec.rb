require "rails_helper"

RSpec.describe "Ordering Application composition" do
  it "persists an empty Draft without a premature Payment through the canonical use case" do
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
      idempotency_key: "application-composition-create"
    )

    expect(Orders::Infrastructure::Persistence::OrderRecord.find(result.order.id.to_s)).to have_attributes(
      status: "draft",
      total_amount: 0,
      order_number: a_string_matching(/\AAF-[0-9A-F]{12}\z/)
    )
    expect(result.payment_reference).to be_nil
    expect(Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: result.order.id.to_s)).to be_empty
  end

  it "uses the validated configured payment window exactly" do
    previous_window = Rails.configuration.x.orders.payment_window_seconds
    actor_id = SecureRandom.uuid
    now = Time.utc(2026, 11, 14, 10, 0, 0)
    order = create_order_draft_record(
      actor_id: actor_id,
      branch_id: SecureRandom.uuid,
      channel: "takeaway",
      total_amount: 80_000,
      currency_code: "VND",
      idempotency_key: "application-composition-window",
      now: now
    )
    Rails.configuration.x.orders.payment_window_seconds = 900

    result = confirm_order_record(
      order_id: order.id,
      actor_id: actor_id,
      idempotency_key: "application-composition-confirm",
      expected_version: order.lock_version,
      now: now
    )

    expect(result.payment_expires_at).to eq(now + 15.minutes)
  ensure
    Rails.configuration.x.orders.payment_window_seconds = previous_window
  end
end
