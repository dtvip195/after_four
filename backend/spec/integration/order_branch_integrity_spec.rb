require "rails_helper"

RSpec.describe "Order Branch relational integrity" do
  let(:now) { Time.utc(2026, 12, 2, 10, 0, 0) }

  it "rejects an Order whose Branch does not exist" do
    expect do
      Orders::Infrastructure::Persistence::OrderRecord.create!(
        id: SecureRandom.uuid,
        created_by_actor_id: SecureRandom.uuid,
        branch_id: SecureRandom.uuid,
        order_number: "AF-ORPHAN",
        channel: "takeaway",
        status: "draft",
        total_amount: 80_000,
        currency_code: "VND",
        creation_idempotency_key: "orphan-branch",
        creation_request_fingerprint: "a" * 64
      )
    end.to raise_error(ActiveRecord::InvalidForeignKey, /fk_orders_branch/)
  end

  it "persists the exact existing Branch reference" do
    branch = create(:branch_record)

    order = create_order_draft_record(
      actor_id: SecureRandom.uuid,
      branch_id: branch.id,
      channel: "takeaway",
      total_amount: 80_000,
      currency_code: "VND",
      idempotency_key: "existing-branch",
      now:
    )

    expect(order.branch_id).to eq(branch.id)
  end
end
