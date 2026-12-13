require "rails_helper"

RSpec.describe "Stage E Customer and Loyalty concurrency", :concurrency do
  self.use_transactional_tests = false

  let(:now) { Time.utc(2026, 12, 14, 2, 0, 0) }

  it "admits one Customer for a mobile number under concurrent registration" do
    scope = create_scope
    ready = Queue.new
    start = Queue.new
    outcomes = Queue.new

    threads = 2.times.map do |index|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          start.pop
          begin
            outcomes << Customers::Infrastructure::Persistence::ActiveRecordRepository.new.register(
              **scope,
              attributes: { display_name: "Synthetic concurrent #{index}", phone: "0901234567" },
              idempotency_key: "stage-e-concurrent-customer-#{index}", now: now
            )
          rescue Customers::Domain::Errors::RuleViolation => error
            outcomes << error
          end
        end
      end
    end
    2.times { ready.pop }
    2.times { start << true }
    threads.each(&:join)
    results = 2.times.map { outcomes.pop }

    expect(results.count { |result| result.is_a?(Array) }).to eq(1)
    expect(results.grep(Customers::Domain::Errors::RuleViolation).map(&:code))
      .to contain_exactly("customer_phone_unavailable")
    expect(Customers::Infrastructure::Persistence::CustomerProfileRecord
      .where(organization_id: scope.fetch(:organization_id)).count).to eq(1)
    expect(Customers::Infrastructure::Persistence::CustomerPhoneAdmissionRecord
      .where(organization_id: scope.fetch(:organization_id), admission_state: "current").count).to eq(1)
  end

  it "records one earning event when the same completed Payment is delivered concurrently" do
    scope = create_scope
    customer, = Customers::Infrastructure::Persistence::ActiveRecordRepository.new.register(
      **scope,
      attributes: { display_name: "Synthetic earning", phone: "0912345678" },
      idempotency_key: "stage-e-concurrent-earning-customer", now: now
    )
    customer_scope = customer.merge(
      organization_id: scope.fetch(:organization_id), brand_id: scope.fetch(:brand_id)
    )
    repository = Loyalty::Infrastructure::Persistence::ActiveRecordRepository.new
    repository.ensure_account(customer: customer_scope, now: now)
    payment_id = SecureRandom.uuid
    ready = Queue.new
    start = Queue.new

    threads = 2.times.map do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          start.pop
          Loyalty::Infrastructure::Persistence::ActiveRecordRepository.new.earn_for_payment(
            customer: customer_scope, branch_id: scope.fetch(:branch_id),
            actor_id: scope.fetch(:actor_id), payment_id: payment_id,
            paid_amount: 125_000, now: now + 1.minute
          )
        end
      end
    end
    2.times { ready.pop }
    2.times { start << true }
    results = threads.map(&:value)

    expect(results.map { |result| result.fetch(:id) }.uniq.one?).to be(true)
    expect(Loyalty::Infrastructure::Persistence::LoyaltyLedgerEntryRecord.where(
      source_type: "payment", source_id: payment_id, movement_type: "earn"
    ).count).to eq(1)
    expect(Loyalty::Infrastructure::Persistence::LoyaltyAccountRecord
      .find_by!(customer_profile_id: customer.fetch(:id))).to have_attributes(
        points_balance: 12, movement_sequence: 1
      )
  end

  it "records one redemption when the same command is retried concurrently" do
    scope = create_scope
    customer, = Customers::Infrastructure::Persistence::ActiveRecordRepository.new.register(
      **scope,
      attributes: { display_name: "Synthetic redemption", phone: "0923456789" },
      idempotency_key: "stage-e-concurrent-redemption-customer", now: now
    )
    customer_scope = customer.merge(
      organization_id: scope.fetch(:organization_id), brand_id: scope.fetch(:brand_id)
    )
    repository = Loyalty::Infrastructure::Persistence::ActiveRecordRepository.new
    repository.ensure_account(customer: customer_scope, now: now)
    repository.earn_for_payment(
      customer: customer_scope, branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id), payment_id: SecureRandom.uuid,
      paid_amount: 125_000, now: now + 1.minute
    )
    order = create_order_draft_record(
      branch_id: scope.fetch(:branch_id), actor_id: scope.fetch(:actor_id),
      channel: "takeaway", total_amount: 60_000, currency_code: "VND",
      idempotency_key: "stage-e-concurrent-redemption-order", now: now
    )
    ready = Queue.new
    start = Queue.new

    threads = 2.times.map do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          start.pop
          Loyalty::Infrastructure::Persistence::ActiveRecordRepository.new.redeem(
            organization_id: scope.fetch(:organization_id), branch_id: scope.fetch(:branch_id),
            actor_id: scope.fetch(:actor_id), customer_id: customer.fetch(:id), order_id: order.id,
            points: 10, order_total: 60_000,
            idempotency_key: "stage-e-concurrent-redemption-command", now: now + 2.minutes
          )
        end
      end
    end
    2.times { ready.pop }
    2.times { start << true }
    results = threads.map(&:value)

    expect(results.map { |result| result.first.fetch(:id) }.uniq.one?).to be(true)
    expect(results.map(&:last)).to contain_exactly(false, true)
    expect(Loyalty::Infrastructure::Persistence::OrderLoyaltyRedemptionRecord
      .where(order_id: order.id).count).to eq(1)
    expect(Loyalty::Infrastructure::Persistence::LoyaltyAccountRecord
      .find_by!(customer_profile_id: customer.fetch(:id))).to have_attributes(
        points_balance: 2, movement_sequence: 2
      )
  end

  private

  def create_scope
    organization = create(:organization_record)
    brand = create(:brand_record, organization: organization)
    branch = create(:branch_record, brand: brand, organization: organization)
    actor = create(:identity_user_record, organization_id: organization.id)
    {
      organization_id: organization.id,
      brand_id: brand.id,
      branch_id: branch.id,
      actor_id: actor.id
    }
  end
end
