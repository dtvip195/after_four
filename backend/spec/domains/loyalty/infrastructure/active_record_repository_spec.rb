require "rails_helper"

RSpec.describe Loyalty::Infrastructure::Persistence::ActiveRecordRepository do
  let(:repository) { described_class.new }
  let(:now) { Time.utc(2026, 12, 14, 0, 0, 0) }

  it "earns once, redeems atomically-ready value and reverses refunds without deleting evidence" do
    scope = create_scope
    repository.ensure_account(customer: scope.fetch(:customer), now: now)
    order = create_order_draft_record(
      branch_id: scope.fetch(:branch_id), actor_id: scope.fetch(:actor_id),
      channel: "takeaway", total_amount: 60_000, currency_code: "VND",
      idempotency_key: "synthetic-loyalty-order-001", now: now
    )
    earning = repository.earn_for_payment(
      customer: scope.fetch(:customer), branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id), payment_id: SecureRandom.uuid,
      paid_amount: 125_000, now: now + 1.minute
    )
    replay = repository.earn_for_payment(
      customer: scope.fetch(:customer), branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id), payment_id: earning.fetch(:source_id),
      paid_amount: 125_000, now: now + 2.minutes
    )
    redemption, replayed = repository.redeem(
      organization_id: scope.dig(:customer, :organization_id),
      branch_id: scope.fetch(:branch_id), actor_id: scope.fetch(:actor_id),
      customer_id: scope.dig(:customer, :id), order_id: order.id,
      points: 10, order_total: 60_000,
      idempotency_key: "loyalty-redemption-synthetic-001", now: now + 3.minutes
    )
    redemption_replay, replayed_again = repository.redeem(
      organization_id: scope.dig(:customer, :organization_id),
      branch_id: scope.fetch(:branch_id), actor_id: scope.fetch(:actor_id),
      customer_id: scope.dig(:customer, :id), order_id: order.id,
      points: 10, order_total: 60_000,
      idempotency_key: "loyalty-redemption-synthetic-001", now: now + 3.minutes
    )
    reversal = repository.reverse_for_refund(
      customer_id: scope.dig(:customer, :id), branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id), payment_id: earning.fetch(:source_id),
      refund_id: SecureRandom.uuid, paid_amount: 125_000,
      cumulative_refunded_amount: 125_000, now: now + 4.minutes
    )

    expect(replay).to eq(earning)
    expect([ replayed, replayed_again ]).to eq([ false, true ])
    expect(redemption_replay).to eq(redemption)
    expect(redemption).to include(points: 10, amount_vnd: 10_000, points_balance: 2)
    expect(reversal).to include(points_delta: -12, balance_after: -10)
    account = Loyalty::Infrastructure::Persistence::LoyaltyAccountRecord.find_by!(
      customer_profile_id: scope.dig(:customer, :id)
    )
    expect(Loyalty::Infrastructure::Persistence::LoyaltyLedgerEntryRecord
      .where(loyalty_account_id: account.id).order(:sequence_number).pluck(:movement_type))
      .to eq(%w[earn redeem refund_reversal])
    expect do
      Loyalty::Infrastructure::Persistence::LoyaltyLedgerEntryRecord.first.destroy!
    end.to raise_error(ActiveRecord::StatementInvalid, /append-only/)
    expect do
      repository.redeem(
        organization_id: scope.dig(:customer, :organization_id),
        branch_id: scope.fetch(:branch_id), actor_id: scope.fetch(:actor_id),
        customer_id: scope.dig(:customer, :id), order_id: order.id,
        points: 11, order_total: 60_000,
        idempotency_key: "loyalty-redemption-synthetic-001", now: now + 5.minutes
      )
    end.to raise_error(Loyalty::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("idempotency_conflict")
    }
  end

  it "binds adjustment requests and decisions to exact actors and replays one atomic decision" do
    scope = create_scope
    account = repository.ensure_account(customer: scope.fetch(:customer), now: now)
    approver = create(
      :identity_user_record, organization_id: scope.dig(:customer, :organization_id)
    )
    request, replayed = repository.request_adjustment(
      organization_id: scope.dig(:customer, :organization_id),
      branch_id: scope.fetch(:branch_id), actor_id: scope.fetch(:actor_id),
      customer_id: scope.dig(:customer, :id), points_delta: 5,
      reason: "Synthetic service recovery", idempotency_key: "loyalty-adjustment-request-001",
      now: now
    )
    replay, replayed_again = repository.request_adjustment(
      organization_id: scope.dig(:customer, :organization_id),
      branch_id: scope.fetch(:branch_id), actor_id: scope.fetch(:actor_id),
      customer_id: scope.dig(:customer, :id), points_delta: 5,
      reason: "Synthetic service recovery", idempotency_key: "loyalty-adjustment-request-001",
      now: now
    )
    decision, decision_replayed = repository.decide_adjustment(
      organization_id: scope.dig(:customer, :organization_id), actor_id: approver.id,
      authority_kind: :owner, request_id: request.fetch(:id), decision: "approve",
      expected_version: request.fetch(:version), idempotency_key: "loyalty-adjustment-decision-001",
      now: now + 1.minute
    )
    decision_replay, decision_replayed_again = repository.decide_adjustment(
      organization_id: scope.dig(:customer, :organization_id), actor_id: approver.id,
      authority_kind: :owner, request_id: request.fetch(:id), decision: "approve",
      expected_version: request.fetch(:version), idempotency_key: "loyalty-adjustment-decision-001",
      now: now + 2.minutes
    )

    expect([ replayed, replayed_again, decision_replayed, decision_replayed_again ])
      .to eq([ false, true, false, true ])
    expect(replay).to eq(request)
    expect(decision_replay).to eq(decision)
    expect(decision).to include(status: "approved", decided_by_actor_id: approver.id)
    expect(Loyalty::Infrastructure::Persistence::LoyaltyLedgerEntryRecord.where(
      loyalty_account_id: account.fetch(:id), movement_type: "manual_adjustment"
    ).count).to eq(1)
    expect(Loyalty::Infrastructure::Persistence::LoyaltyAccountRecord.find(account.fetch(:id)))
      .to have_attributes(points_balance: 5, movement_sequence: 1)
    expect do
      repository.request_adjustment(
        organization_id: scope.dig(:customer, :organization_id),
        branch_id: scope.fetch(:branch_id), actor_id: approver.id,
        customer_id: scope.dig(:customer, :id), points_delta: 5,
        reason: "Synthetic service recovery", idempotency_key: "loyalty-adjustment-request-001",
        now: now
      )
    end.to raise_error(Loyalty::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("idempotency_conflict")
    }
  end

  private

  def create_scope
    organization = create(:organization_record)
    brand = create(:brand_record, organization: organization)
    branch = create(:branch_record, brand: brand)
    actor = create(:identity_user_record, organization_id: organization.id)
    {
      customer: {
        id: SecureRandom.uuid,
        organization_id: organization.id,
        brand_id: brand.id,
        lifecycle_status: "active"
      },
      branch_id: branch.id,
      actor_id: actor.id
    }.tap do |scope|
      Customers::Infrastructure::Persistence::CustomerProfileRecord.create!(
        id: scope.dig(:customer, :id), organization_id: organization.id, brand_id: brand.id,
        created_branch_id: branch.id, lifecycle_status: "active", profile_ciphertext: "synthetic",
        phone_digest: "a" * 64, phone_last_four: "0000", contact_verification_state: "unverified",
        preferred_language: "vi", creation_idempotency_key: "synthetic-loyalty-customer-001",
        created_by_actor_id: actor.id, updated_by_actor_id: actor.id
      )
    end
  end
end
