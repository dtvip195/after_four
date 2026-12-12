require "rails_helper"

RSpec.describe CashManagement::Domain::Aggregates::CashSession do
  subject(:session) do
    described_class.open(
      id: SecureRandom.uuid,
      organization_id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid,
      drawer_id: SecureRandom.uuid,
      operating_day: Date.new(2026, 12, 12),
      custodian_actor_id: SecureRandom.uuid,
      opening_amount: 2_000_000,
      opened_at: now
    )
  end

  let(:now) { Time.utc(2026, 12, 12, 1) }

  it "derives expected cash from immutable inflows and outflows" do
    session.append_movement!(
      movement_id: SecureRandom.uuid,
      movement_type: "customer_receipt",
      amount: 120_000,
      occurred_at: now + 1.minute
    )
    session.append_movement!(
      movement_id: SecureRandom.uuid,
      movement_type: "cash_refund",
      amount: 20_000,
      occurred_at: now + 2.minutes
    )

    expect(session.expected_amount).to eq(2_100_000)
    expect(session.movements.map(&:movement_type)).to eq(%w[customer_receipt cash_refund])
  end

  it "keeps every nonzero variance visible until Owner disposition" do
    session.begin_count!(actor_id: session.custodian_actor_id, at: now + 1.hour)
    session.record_count!(
      count_id: SecureRandom.uuid,
      actor_id: session.custodian_actor_id,
      actual_amount: 1_999_000,
      reason: "Thiếu tiền mặt khi kiểm đếm",
      at: now + 1.hour + 1.minute
    )

    expect(session).to have_attributes(
      status: "discrepancy_review",
      variance_amount: -1_000,
      discrepancy_disposition: nil
    )
    expect { session.close!(actor_id: SecureRandom.uuid, authority_kind: :branch_manager, at: now + 2.hours) }
      .to raise_error(CashManagement::Domain::Errors::RuleViolation, /Owner disposition/)

    session.disposition!(
      actor_id: SecureRandom.uuid,
      authority_kind: :owner,
      classification: "custody_exception",
      reason: "Owner reviewed retained variance",
      at: now + 2.hours
    )
    session.close!(actor_id: SecureRandom.uuid, authority_kind: :owner, at: now + 2.hours + 1.minute)

    expect(session).to have_attributes(
      status: "closed",
      variance_amount: -1_000,
      discrepancy_disposition: "custody_exception"
    )
  end

  it "rejects movement after counting starts and rejects silent discrepancy" do
    session.begin_count!(actor_id: session.custodian_actor_id, at: now + 1.hour)

    expect do
      session.append_movement!(
        movement_id: SecureRandom.uuid,
        movement_type: "top_up",
        amount: 100_000,
        occurred_at: now + 1.hour + 1.minute
      )
    end.to raise_error(CashManagement::Domain::Errors::RuleViolation, /open Cash Session/)

    expect do
      session.record_count!(
        count_id: SecureRandom.uuid,
        actor_id: session.custodian_actor_id,
        actual_amount: 1_999_000,
        reason: nil,
        at: now + 1.hour + 2.minutes
      )
    end.to raise_error(CashManagement::Domain::Errors::RuleViolation, /reason/)
  end
end
