require "rails_helper"

RSpec.describe CashManagement::Domain::Aggregates::CashSession do
  subject(:session) do
    described_class.open(
      id: SecureRandom.uuid,
      brand_id: SecureRandom.uuid,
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

  it "keeps every nonzero variance visible until explicitly authorized disposition" do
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
    expect { session.close!(actor_id: SecureRandom.uuid, authority_kind: :permission_profile, at: now + 2.hours) }
      .to raise_error(CashManagement::Domain::Errors::RuleViolation, /cash-disposition grant/)

    session.disposition!(
      actor_id: SecureRandom.uuid,
      authority_kind: :permission_profile,
      classification: "custody_exception",
      reason: "Authorized reviewer retained the variance",
      at: now + 2.hours
    )
    session.close!(actor_id: SecureRandom.uuid, authority_kind: :permission_profile, at: now + 2.hours + 1.minute)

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

  it "owns forced-close and handover custody invariants" do
    expect do
      session.force_close!(
        actor_id: SecureRandom.uuid,
        authority_kind: nil,
        actual_amount: 2_000_000,
        reason: "Caller lacks force-close authority",
        at: now + 1.hour
      )
    end.to raise_error(CashManagement::Domain::Errors::RuleViolation, /force-close grant/)

    incoming_actor_id = SecureRandom.uuid
    session.request_handover!(
      outgoing_actor_id: session.custodian_actor_id,
      incoming_actor_id:,
      actual_amount: 2_000_000,
      reason: nil,
      unresolved_discrepancy: false,
      at: now + 1.hour
    )
    expect(session).to have_attributes(status: "handover_pending", variance_amount: 0)
    expect do
      session.accept_handover!(
        actor_id: SecureRandom.uuid,
        expected_incoming_actor_id: incoming_actor_id,
        unresolved_discrepancy: false,
        at: now + 2.hours
      )
    end.to raise_error(CashManagement::Domain::Errors::RuleViolation, /incoming custodian/)

    session.accept_handover!(
      actor_id: incoming_actor_id,
      expected_incoming_actor_id: incoming_actor_id,
      unresolved_discrepancy: false,
      at: now + 2.hours
    )
    expect(session).to have_attributes(status: "closed", closed_by_actor_id: incoming_actor_id)
  end

  it "owns manual movement separation and cash Refund custody invariants" do
    approver_id = session.custodian_actor_id
    session.authorize_manual_movement!(
      movement_type: "top_up",
      direction: 1,
      linked_discrepancy_disposition: nil
    )
    expect do
      session.validate_movement_execution!(
        authorized_cash_session_id: session.id,
        approver_actor_id: approver_id,
        executor_actor_id: approver_id
      )
    end.to raise_error(CashManagement::Domain::Errors::RuleViolation, /different actors/)

    expect do
      session.append_source_movement!(
        movement_id: SecureRandom.uuid,
        movement_type: "cash_refund",
        amount: 10_000,
        actor_id: SecureRandom.uuid,
        authority_kind: nil,
        occurred_at: now + 1.minute
      )
    end.to raise_error(CashManagement::Domain::Errors::RuleViolation, /current custodian/)

    session.append_source_movement!(
      movement_id: SecureRandom.uuid,
      movement_type: "cash_refund",
      amount: 10_000,
      actor_id: SecureRandom.uuid,
      authority_kind: :permission_profile,
      occurred_at: now + 1.minute
    )
    expect(session.expected_amount).to eq(1_990_000)
  end
end
