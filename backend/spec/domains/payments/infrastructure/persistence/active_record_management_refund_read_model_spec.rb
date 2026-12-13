require "rails_helper"

RSpec.describe Payments::Infrastructure::Persistence::ActiveRecordManagementRefundReadModel do
  it "returns only succeeded refunds before the requested historical cutoff" do
    organization = create(:organization_record)
    brand = create(:brand_record, organization: organization)
    branch = create(:branch_record, brand: brand)
    actor = create(:identity_user_record, organization_id: organization.id)
    order = Orders::Infrastructure::Persistence::OrderRecord.create!(
      id: SecureRandom.uuid,
      branch_id: branch.id,
      created_by_actor_id: actor.id,
      order_number: "SYNTH-REFUND-#{SecureRandom.hex(4)}",
      channel: "dine_in",
      status: "closed",
      total_amount: 100_000,
      currency_code: "VND",
      creation_idempotency_key: "synthetic-refund-order-#{SecureRandom.uuid}",
      creation_request_fingerprint: "a" * 64,
      commercial_schema_version: 2,
      confirmed_at: Time.utc(2026, 12, 13, 7),
      created_at: Time.utc(2026, 12, 13, 6),
      updated_at: Time.utc(2026, 12, 13, 7)
    )
    payment = Payments::Infrastructure::Persistence::PaymentRecord.create!(
      id: SecureRandom.uuid,
      order_id: order.id,
      funding_status: "partially_refunded",
      attempt_activity: "idle",
      target_amount: 100_000,
      successful_amount: 100_000,
      refunded_amount: 30_000,
      currency_code: "VND",
      fully_settled_at: Time.utc(2026, 12, 13, 7),
      created_at: Time.utc(2026, 12, 13, 7),
      updated_at: Time.utc(2026, 12, 13, 11)
    )
    create_refund(
      organization: organization, branch: branch, actor: actor, order: order,
      payment: payment, amount: 20_000, status: "succeeded",
      approved_at: Time.utc(2026, 12, 13, 8), succeeded_at: Time.utc(2026, 12, 13, 9)
    )
    create_refund(
      organization: organization, branch: branch, actor: actor, order: order,
      payment: payment, amount: 5_000, status: "failed",
      approved_at: Time.utc(2026, 12, 13, 9), succeeded_at: nil
    )
    create_refund(
      organization: organization, branch: branch, actor: actor, order: order,
      payment: payment, amount: 10_000, status: "succeeded",
      approved_at: Time.utc(2026, 12, 13, 10), succeeded_at: Time.utc(2026, 12, 13, 11)
    )

    result = described_class.new.succeeded_totals(
      branch_reference: Payments::Application::Contracts::BranchReference.new(branch.id),
      order_references: [ Payments::Application::Contracts::OrderReference.new(order.id) ],
      before: Time.utc(2026, 12, 13, 10)
    )

    expect(result).to be_found
    expect(result.facts).to contain_exactly(have_attributes(
      order_id: order.id.to_s, amount: 20_000, currency_code: "VND"
    ))
  end

  private

  def create_refund(organization:, branch:, actor:, order:, payment:, amount:, status:, approved_at:, succeeded_at:)
    Payments::Infrastructure::Persistence::RefundRecord.create!(
      id: SecureRandom.uuid,
      organization_id: organization.id,
      branch_id: branch.id,
      order_id: order.id,
      payment_id: payment.id,
      amount: amount,
      currency_code: "VND",
      refund_method: "cash_manual",
      status: status,
      request_idempotency_key: "synthetic-refund-#{SecureRandom.uuid}",
      requested_by_actor_id: actor.id,
      requested_at: approved_at - 60,
      approved_at: approved_at,
      succeeded_at: succeeded_at,
      latest_failure_code: status == "failed" ? "synthetic_failure" : nil,
      created_at: approved_at - 60,
      updated_at: succeeded_at || approved_at
    )
  end
end
