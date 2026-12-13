require "rails_helper"

RSpec.describe Preparation::Domain::Aggregates::Handoff do
  let(:now) { Time.utc(2026, 12, 13, 8, 0, 0) }

  it "separates readiness from recipient-confirmed handoff" do
    handoff = described_class.ready(
      id: SecureRandom.uuid,
      ticket_id: SecureRandom.uuid,
      order_id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid,
      ready_by_actor_id: SecureRandom.uuid,
      ready_at: now
    )

    expect(handoff.status).to eq("ready")
    handoff.hand_over(
      actor_id: SecureRandom.uuid,
      linkage_basis: "order_reference",
      confirmation_method: "verbal_order_match",
      expected_version: 0,
      now: now + 2.minutes
    )
    expect(handoff.status).to eq("handed_over")
    expect(handoff.lock_version).to eq(1)
  end

  it "fails closed for an unsupported evidence combination" do
    handoff = described_class.ready(
      id: SecureRandom.uuid,
      ticket_id: SecureRandom.uuid,
      order_id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid,
      ready_by_actor_id: SecureRandom.uuid,
      ready_at: now
    )

    expect do
      handoff.hand_over(
        actor_id: SecureRandom.uuid,
        linkage_basis: "table_reference",
        confirmation_method: "verbal_order_match",
        expected_version: 0,
        now: now
      )
    end.to raise_error(Preparation::Domain::Errors::RuleViolation, /evidence/i)
  end
end
