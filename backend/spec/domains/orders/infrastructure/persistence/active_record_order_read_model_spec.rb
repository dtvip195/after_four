require "rails_helper"

RSpec.describe Orders::Infrastructure::Persistence::ActiveRecordOrderReadModel do
  let(:branch_reference_class) { Orders::Application::Contracts::BranchReference }
  let(:branch_id) { "11111111-1111-4111-8111-111111111111" }
  let(:other_branch_id) { "22222222-2222-4222-8222-222222222222" }
  let(:failure_reference_value) { "33333333-3333-4333-8333-333333333333" }
  let(:read_scope) do
    Orders::Application::Contracts::OrderReadScope.__send__(
      :issue, mode: :all, branch_id:
    )
  end

  it "reads only the exact Branch and status with stable pagination and bounded queries" do
    older = create_order(branch_id: branch_id, status: "draft", updated_at: 2.minutes.ago)
    newer = create_order(branch_id: branch_id, status: "draft", updated_at: 1.minute.ago)
    create_order(branch_id: branch_id, status: "cancelled")
    create_order(branch_id: other_branch_id, status: "draft")
    observed_sql = []
    subscriber = lambda do |_name, _started, _finished, _unique_id, payload|
      sql = payload.fetch(:sql).strip
      observed_sql << sql if payload.fetch(:name) != "SCHEMA" && sql.match?(/\ASELECT\b/i)
    end

    first, second = ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") do
      reader = described_class.new
      first_page = reader.list(
        branch_reference: branch_reference_class.new(branch_id), status: "draft", cursor: nil,
        limit: 1, read_scope:
      )
      cursor = Orders::Application::Contracts::OrderCursor.new(
        updated_at: first_page.facts.last.updated_at,
        id: first_page.facts.last.id
      )
      second_page = reader.list(
        branch_reference: branch_reference_class.new(branch_id), status: "draft", cursor: cursor,
        limit: 10, read_scope:
      )
      [ first_page, second_page ]
    end

    expect(first).to be_found
    expect(first.facts.map(&:id)).to eq([ newer.id ])
    expect(second.facts.map(&:id)).to eq([ older.id ])
    expect((first.facts + second.facts).map(&:branch_id).uniq).to eq([ branch_id ])
    expect(first.facts + second.facts).to all(be_a(Orders::Application::Ports::OrderReadModel::Fact))
    expect(observed_sql.length).to eq(2)
    expect(observed_sql.join(" ")).not_to match(/\b(?:COUNT|OFFSET)\b/i)
  end

  it "returns a found empty page for an absent exact Branch" do
    result = described_class.new.list(
      branch_reference: branch_reference_class.new(branch_id), status: nil, cursor: nil, limit: 10,
      read_scope:
    )

    expect(result).to be_found
    expect(result.facts).to eq([])
  end

  it "finds only an exact Order inside the exact Branch" do
    order = create_order(branch_id: branch_id, status: "draft")

    found = described_class.new.find(
      branch_reference: branch_reference_class.new(branch_id),
      order_reference: Orders::Application::Contracts::OrderReference.new(order.id),
      read_scope:
    )
    other_scope = Orders::Application::Contracts::OrderReadScope.__send__(
      :issue, mode: :all, branch_id: other_branch_id
    )
    hidden = described_class.new.find(
      branch_reference: branch_reference_class.new(other_branch_id),
      order_reference: Orders::Application::Contracts::OrderReference.new(order.id),
      read_scope: other_scope
    )

    expect(found).to be_found
    expect(found.fact.id).to eq(order.id)
    expect(hidden).to be_not_found
  end

  it "applies the current business-day boundary to collection and direct reads" do
    starts_at = Time.utc(2026, 3, 8, 5, 0, 0)
    ends_at = Time.utc(2026, 3, 9, 4, 0, 0)
    before = create_order(branch_id:, status: "draft", created_at: starts_at - 1.second)
    first = create_order(branch_id:, status: "draft", created_at: starts_at)
    last = create_order(branch_id:, status: "draft", created_at: ends_at - 1.second)
    after = create_order(branch_id:, status: "draft", created_at: ends_at)
    current_day_scope = Orders::Application::Contracts::OrderReadScope.__send__(
      :issue,
      mode: :current_business_day,
      branch_id:,
      starts_at:,
      ends_at:
    )

    listed = described_class.new.list(
      branch_reference: branch_reference_class.new(branch_id), status: nil, cursor: nil,
      limit: 10, read_scope: current_day_scope
    )

    expect(listed.facts.map(&:id)).to contain_exactly(first.id, last.id)
    [ before, after ].each do |hidden|
      expect(
        described_class.new.find(
          branch_reference: branch_reference_class.new(branch_id),
          order_reference: Orders::Application::Contracts::OrderReference.new(hidden.id),
          read_scope: current_day_scope
        )
      ).to be_not_found
    end
    expect(
      described_class.new.find(
        branch_reference: branch_reference_class.new(branch_id),
        order_reference: Orders::Application::Contracts::OrderReference.new(first.id),
        read_scope: current_day_scope
      )
    ).to be_found
  end

  it "applies the exact Branch and current business-day scope to customer history" do
    customer_id = create_customer_for_branch(branch_id).id.to_s
    other_customer_id = create_customer_for_branch(branch_id).id.to_s
    starts_at = Time.utc(2026, 3, 8, 5, 0, 0)
    ends_at = Time.utc(2026, 3, 9, 4, 0, 0)
    previous_day = create_order(
      branch_id:, status: "confirmed", customer_profile_id: customer_id,
      created_at: starts_at - 1.second
    )
    visible = create_order(
      branch_id:, status: "confirmed", customer_profile_id: customer_id,
      created_at: starts_at
    )
    other_customer = create_order(
      branch_id:, status: "confirmed", customer_profile_id: other_customer_id,
      created_at: starts_at + 1.hour
    )
    current_day_scope = Orders::Application::Contracts::OrderReadScope.__send__(
      :issue,
      mode: :current_business_day,
      branch_id:,
      starts_at:,
      ends_at:
    )

    result = described_class.new.list_for_customer(
      branch_reference: branch_reference_class.new(branch_id),
      customer_id:,
      limit: 100,
      read_scope: current_day_scope
    )

    expect(result).to be_found
    expect(result.facts.map(&:id)).to eq([ visible.id ])
    expect(result.facts.map(&:id)).not_to include(
      previous_day.id, other_customer.id
    )
  end

  it "rejects untyped and structurally invalid inputs before persistence access" do
    reader = described_class.new

    expect do
      reader.list(branch_reference: branch_id, status: nil, cursor: nil, limit: 10, read_scope:)
    end.to raise_error(ArgumentError, /branch_reference/)
    expect do
      reader.list(
        branch_reference: branch_reference_class.new(branch_id), status: "unknown", cursor: nil,
        limit: 10, read_scope:
      )
    end.to raise_error(ArgumentError, /status/)
    expect do
      reader.list(
        branch_reference: branch_reference_class.new(branch_id), status: nil, cursor: nil,
        limit: 10, read_scope: Object.new
      )
    end.to raise_error(ArgumentError, /read_scope/)
  end

  it "maps only narrow availability failures and lets SQL defects propagate" do
    recognized = ActiveRecord::ConnectionTimeoutError.new("pool unavailable")
    result = reader_raising(recognized).list(
      branch_reference: branch_reference_class.new(branch_id), status: nil, cursor: nil, limit: 10,
      read_scope:
    )

    expect(result).to be_unavailable
    expect(result.failure_reference.value).to eq(failure_reference_value)

    rejected = ActiveRecord::StatementInvalid.new("bad SQL")
    expect do
      reader_raising(rejected).list(
        branch_reference: branch_reference_class.new(branch_id), status: nil, cursor: nil, limit: 10,
        read_scope:
      )
    end.to raise_error(ActiveRecord::StatementInvalid, "bad SQL")
  end

  def create_order(
    branch_id:, status:, updated_at: Time.current, created_at: updated_at - 1.minute,
    customer_profile_id: nil
  )
    ensure_order_branch_record(branch_id)
    Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: branch_id,
      created_by_actor_id: SecureRandom.uuid,
      order_number: "AF-#{SecureRandom.hex(6).upcase}",
      channel: "takeaway",
      status: status,
      customer_profile_id: customer_profile_id,
      total_amount: 80_000,
      currency_code: "VND",
      creation_idempotency_key: SecureRandom.uuid,
      creation_request_fingerprint: Digest::SHA256.hexdigest(SecureRandom.uuid),
      created_at:,
      updated_at: updated_at
    )
  end

  def create_customer_for_branch(branch_id)
    branch = ensure_order_branch_record(branch_id)
    actor = create(:identity_user_record, brand_id: branch.brand_id)
    Customers::Infrastructure::Persistence::CustomerProfileRecord.create!(
      brand_id: branch.brand_id,
      created_branch_id: branch.id,
      lifecycle_status: "active",
      profile_ciphertext: "synthetic",
      phone_digest: Digest::SHA256.hexdigest(SecureRandom.uuid),
      phone_last_four: "0000",
      contact_verification_state: "unverified",
      preferred_language: "vi",
      creation_idempotency_key: "order-read-model-customer-#{SecureRandom.uuid}",
      created_by_actor_id: actor.id,
      updated_by_actor_id: actor.id
    )
  end

  def reader_raising(error)
    record_class = class_double(Orders::Infrastructure::Persistence::OrderRecord)
    allow(record_class).to receive(:where).and_raise(error)
    described_class.new(
      record_class: record_class,
      failure_reference_generator: -> { failure_reference_value }
    )
  end
end
