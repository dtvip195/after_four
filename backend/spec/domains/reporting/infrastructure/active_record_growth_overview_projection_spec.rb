require "rails_helper"

RSpec.describe Reporting::Infrastructure::Persistence::ActiveRecordGrowthOverviewProjection do
  let(:now) { Time.utc(2026, 12, 14, 4, 0, 0) }

  it "projects authoritative Branch attribution and Organization-wide Customer and Loyalty totals" do
    organization = create(:organization_record)
    brand = create(:brand_record, organization: organization)
    first_branch = create(:branch_record, brand: brand, organization: organization)
    second_branch = create(:branch_record, brand: brand, organization: organization)
    actor = create(:identity_user_record, organization_id: organization.id)
    first_customer = create_customer(
      organization:, brand:, branch: first_branch, actor:, digest: "a" * 64, key: "growth-customer-1"
    )
    second_customer = create_customer(
      organization:, brand:, branch: second_branch, actor:, digest: "b" * 64, key: "growth-customer-2"
    )
    create_account(first_customer, branch: first_branch, actor: actor, points: 12)
    create_account(second_customer, branch: second_branch, actor: actor, points: 8)
    first_order = create_order(first_branch, actor, 80_000, "growth-order-1")
    create_order(second_branch, actor, 45_000, "growth-order-2")
    Payments::Infrastructure::Persistence::PaymentRecord.find_by!(order_id: first_order.id).update!(
      funding_status: "partially_refunded",
      successful_amount: 80_000,
      refunded_amount: 10_000
    )

    result = ReportingComposition.growth_overview.call(
      branch_ids: [ first_branch.id, second_branch.id ],
      organization_ids: [ organization.id ]
    )

    expect(result.fetch(:branches).fetch(first_branch.id)).to include(
      customer_profiles_created: 1, orders: 1, gross_sales_vnd: 80_000,
      loyalty_redemption_vnd: 0, successful_payment_vnd: 80_000, refunded_vnd: 10_000
    )
    expect(result.fetch(:branches).fetch(second_branch.id)).to include(
      customer_profiles_created: 1, orders: 1, gross_sales_vnd: 45_000
    )
    expect(result.fetch(:totals)).to eq(
      active_customers: 2, open_privacy_cases: 0, outstanding_loyalty_points: 20
    )
  end

  private

  def create_customer(organization:, brand:, branch:, actor:, digest:, key:)
    Customers::Infrastructure::Persistence::CustomerProfileRecord.create!(
      organization_id: organization.id, brand_id: brand.id, created_branch_id: branch.id,
      lifecycle_status: "active", profile_ciphertext: "synthetic", phone_digest: digest,
      phone_last_four: "0000", contact_verification_state: "unverified",
      preferred_language: "vi", creation_idempotency_key: key,
      created_by_actor_id: actor.id, updated_by_actor_id: actor.id
    )
  end

  def create_account(customer, branch:, actor:, points:)
    repository = Loyalty::Infrastructure::Persistence::ActiveRecordRepository.new
    profile = {
      id: customer.id, organization_id: customer.organization_id,
      brand_id: customer.brand_id, lifecycle_status: "active"
    }
    repository.ensure_account(customer: profile, now: now)
    repository.earn_for_payment(
      customer: profile, branch_id: branch.id, actor_id: actor.id,
      payment_id: SecureRandom.uuid, paid_amount: points * 10_000, now: now
    )
  end

  def create_order(branch, actor, total, key)
    create_order_draft_record(
      branch_id: branch.id, actor_id: actor.id, channel: "takeaway",
      total_amount: total, currency_code: "VND", idempotency_key: key, now: now
    )
  end
end
