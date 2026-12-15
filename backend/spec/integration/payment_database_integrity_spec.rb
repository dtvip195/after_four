require "rails_helper"

RSpec.describe "payment database integrity" do
  it "allows an empty zero-total Draft without a Payment" do
    branch_id = SecureRandom.uuid
    ensure_order_branch_record(branch_id)

    attributes = order_attributes(
        branch_id: branch_id,
        status: "draft",
        total_amount: 0
      )
    expect do
      Orders::Infrastructure::Persistence::OrderRecord.insert_all!([ attributes ])
    end.to change(Orders::Infrastructure::Persistence::OrderRecord, :count).by(1)

    order = Orders::Infrastructure::Persistence::OrderRecord.find(attributes.fetch(:id))
    expect(Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: order.id)).to be_empty
  end

  it "rejects a Confirmed Order that has no exact Payment at deferred constraint time" do
    branch_id = SecureRandom.uuid
    ensure_order_branch_record(branch_id)

    expect do
      Orders::Infrastructure::Persistence::OrderRecord.transaction(requires_new: true) do
        Orders::Infrastructure::Persistence::OrderRecord.insert_all!([ order_attributes(
          branch_id: branch_id,
          status: "confirmed",
          total_amount: 80_000,
          confirmation_idempotency_key: "missing-payment-confirm",
          confirmed_at: Time.utc(2026, 11, 14, 10, 1, 0),
          payment_expires_at: Time.utc(2026, 11, 14, 10, 6, 0)
        ) ])
        enforce_deferred_constraints!
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /payment_order_contract/)
  ensure
    defer_constraints!
  end

  it "rejects deletion of the required Payment from a Confirmed Order" do
    order = create_order
    confirm_order_record(
      order_id: order.id,
      actor_id: SecureRandom.uuid,
      idempotency_key: "database-integrity-confirm-delete-payment",
      expected_version: order.lock_version,
      now: Time.utc(2026, 11, 14, 10, 1, 0)
    )

    expect do
      Payments::Infrastructure::Persistence::PaymentRecord.transaction(requires_new: true) do
        payment_for(order).delete
        enforce_deferred_constraints!
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /payment_order_contract/)
  ensure
    defer_constraints!
  end

  it "rejects a POS 2D confirmation with an exact Payment but no sold items" do
    branch_id = SecureRandom.uuid
    ensure_order_branch_record(branch_id)
    attributes = order_attributes(branch_id: branch_id, status: "draft", total_amount: 80_000)
      .merge(commercial_schema_version: 2)
    order_id = attributes.fetch(:id)
    Orders::Infrastructure::Persistence::OrderRecord.insert_all!([ attributes ])

    expect do
      Orders::Infrastructure::Persistence::OrderRecord.transaction(requires_new: true) do
        Payments::Infrastructure::Persistence::PaymentRecord.create!(
          order_id: order_id,
          target_amount: 80_000,
          currency_code: "VND"
        )
        Orders::Infrastructure::Persistence::OrderRecord.where(id: order_id).update_all(
          status: "confirmed",
          confirmation_idempotency_key: "empty-pos2d-confirm",
          confirmation_request_fingerprint: "e" * 64,
          confirmed_at: Time.utc(2026, 11, 14, 10, 1, 0),
          payment_expires_at: Time.utc(2026, 11, 14, 10, 6, 0)
        )
        enforce_deferred_constraints!
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /order_item_contract/)
  ensure
    defer_constraints!
  end

  it "prevents a Payment target or currency from drifting from its Order" do
    order = create_order(total_amount: 80_000)
    payment = payment_for(order)

    expect do
      Payments::Infrastructure::Persistence::PaymentRecord.transaction(requires_new: true) do
        payment.update_columns(target_amount: 40_000)
        enforce_deferred_constraints!
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /payment_order_contract/)
    expect do
      Payments::Infrastructure::Persistence::PaymentRecord.transaction(requires_new: true) do
        payment.update_columns(currency_code: "USD")
        enforce_deferred_constraints!
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /payment_order_contract/)
    expect do
      Orders::Infrastructure::Persistence::OrderRecord.transaction(requires_new: true) do
        order.update_columns(total_amount: 40_000)
        enforce_deferred_constraints!
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /payment_order_contract/)

    expect(payment.reload).to have_attributes(target_amount: 80_000, currency_code: "VND")
    expect(order.reload).to have_attributes(total_amount: 80_000, currency_code: "VND")
  ensure
    defer_constraints!
  end

  it "allows an atomic Draft reprice and freezes commercial identity after confirmation" do
    order = create_order(total_amount: 80_000)
    payment = payment_for(order)

    Orders::Infrastructure::Persistence::OrderRecord.transaction(requires_new: true) do
      order.update_columns(total_amount: 90_000)
      payment.update_columns(target_amount: 90_000)
      enforce_deferred_constraints!
    end
    expect(order.reload.total_amount).to eq(90_000)
    expect(payment.reload.target_amount).to eq(90_000)

    confirm_order_record(
      order_id: order.id,
      actor_id: SecureRandom.uuid,
      idempotency_key: "database-integrity-confirm-freeze-#{SecureRandom.uuid}",
      expected_version: order.lock_version,
      now: Time.utc(2026, 11, 14, 10, 1, 0)
    )
    expect do
      Orders::Infrastructure::Persistence::OrderRecord.transaction(requires_new: true) do
        order.update_columns(total_amount: 100_000)
        payment.update_columns(target_amount: 100_000)
        enforce_deferred_constraints!
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /payment_order_contract/)
  ensure
    defer_constraints!
  end

  it "rejects fully paid without successful Payment Attempt evidence" do
    payment = payment_for(create_order)

    expect do
      Payments::Infrastructure::Persistence::PaymentRecord.transaction(requires_new: true) do
        payment.update_columns(funding_status: "fully_paid", successful_amount: 0)
        ActiveRecord::Base.connection.execute("SET CONSTRAINTS ALL IMMEDIATE")
      end
    end.to raise_error(ActiveRecord::StatementInvalid)

    expect(payment.reload).to have_attributes(funding_status: "unpaid", successful_amount: 0)
  end

  it "rejects fully paid when succeeded Payment Attempts are below the target" do
    payment = payment_for(create_order(total_amount: 80_000))

    expect do
      Payments::Infrastructure::Persistence::PaymentRecord.transaction(requires_new: true) do
        insert_attempt(payment, requested_amount: 40_000, confirmed_amount: 40_000)
        payment.update_columns(funding_status: "fully_paid", successful_amount: 40_000)
        enforce_deferred_constraints!
      end
    end.to raise_error(ActiveRecord::StatementInvalid)

    expect(payment.reload).to have_attributes(funding_status: "unpaid", successful_amount: 0)
    expect(payment.payment_attempt_records).to be_empty
  end

  it "accepts exact fully paid funding for a non-dispatch-eligible Draft" do
    payment = payment_for(create_order(total_amount: 80_000))

    Payments::Infrastructure::Persistence::PaymentRecord.transaction(requires_new: true) do
      insert_attempt(payment)
      payment.update_columns(
        funding_status: "fully_paid",
        successful_amount: 80_000,
        fully_settled_at: Time.utc(2026, 11, 14, 10, 1, 0)
      )
      enforce_deferred_constraints!
    end

    expect(payment.reload).to have_attributes(funding_status: "fully_paid", successful_amount: 80_000)
    expect(payment.payment_attempt_records.where(status: "succeeded").sum(:confirmed_amount)).to eq(80_000)
  ensure
    defer_constraints!
  end

  it "rejects succeeded Payment Attempts missing required evidence" do
    payment = payment_for(create_order)
    missing_evidence = [
      { method: nil },
      { requested_amount: nil },
      { currency_code: nil },
      { idempotency_key: nil },
      { confirmed_by_actor_id: nil },
      { confirmed_at: nil },
      { confirmed_amount: nil },
      { failure_code: "provider_error" }
    ]

    missing_evidence.each do |override|
      expect do
        Payments::Infrastructure::Persistence::PaymentAttemptRecord.transaction(requires_new: true) { insert_attempt(payment, **override) }
      end.to raise_error(ActiveRecord::StatementInvalid), "expected database rejection for #{override.keys.first}"
    end

    expect(payment.payment_attempt_records).to be_empty
  end

  it "rejects a succeeded Payment Attempt whose confirmed amount differs from requested amount" do
    payment = payment_for(create_order)

    expect do
      Payments::Infrastructure::Persistence::PaymentAttemptRecord.transaction(requires_new: true) do
        insert_attempt(payment, requested_amount: 80_000, confirmed_amount: 79_999)
      end
    end.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "rejects a Preparation Dispatch that joins an Order to another Order's Payment" do
    order = create_order
    other_payment = payment_for(create_order)

    expect do
      Preparation::Infrastructure::Persistence::DispatchRecord.insert_all!([ dispatch_attributes(order, payment: other_payment) ])
    end.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "rejects a Preparation Dispatch whose Branch differs from its Order" do
    order = create_order

    expect do
      Preparation::Infrastructure::Persistence::DispatchRecord.insert_all!([
        dispatch_attributes(order, payment: payment_for(order), branch_id: SecureRandom.uuid)
      ])
    end.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "rejects a Payment Review Case whose Order differs from its Payment" do
    settled_order = settle_order
    other_order = create_order

    expect do
      Payments::Infrastructure::Persistence::PaymentReviewCaseRecord.insert_all!([
        review_case_attributes(
          order: other_order,
          payment: payment_for(settled_order),
          attempt: payment_for(settled_order).payment_attempt_records.find_by!(status: "succeeded")
        )
      ])
    end.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "rejects a Payment Review Case whose Attempt belongs to another Payment" do
    settled_order = settle_order
    other_settled_order = settle_order

    expect do
      Payments::Infrastructure::Persistence::PaymentReviewCaseRecord.insert_all!([
        review_case_attributes(
          order: settled_order,
          payment: payment_for(settled_order),
          attempt: payment_for(other_settled_order).payment_attempt_records.find_by!(status: "succeeded")
        )
      ])
    end.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "keeps the current valid settlement and dispatch path working" do
    order = settle_order

    expect(payment_for(order).reload).to have_attributes(funding_status: "fully_paid", successful_amount: 80_000)
    expect(preparation_dispatch_for(order)).to have_attributes(
      payment_id: payment_for(order).id,
      branch_id: order.branch_id,
      status: "pending"
    )
  end

  def create_order(branch_id: SecureRandom.uuid, total_amount: 80_000)
    create_order_draft_record(
      actor_id: SecureRandom.uuid,
      branch_id: branch_id,
      channel: "takeaway",
      total_amount: total_amount,
      currency_code: "VND",
      idempotency_key: "database-integrity-#{SecureRandom.uuid}",
      now: Time.utc(2026, 11, 14, 10, 0, 0)
    )
  end

  def order_attributes(branch_id:, status:, total_amount:, **overrides)
    now = Time.utc(2026, 11, 14, 10, 0, 0)
    {
      id: SecureRandom.uuid,
      branch_id: branch_id,
      created_by_actor_id: SecureRandom.uuid,
      order_number: "AF-#{SecureRandom.hex(6).upcase}",
      channel: "takeaway",
      status: status,
      total_amount: total_amount,
      currency_code: "VND",
      commercial_schema_version: 1,
      creation_idempotency_key: "database-integrity-empty-#{SecureRandom.uuid}",
      creation_request_fingerprint: Digest::SHA256.hexdigest(SecureRandom.uuid),
      lock_version: 0,
      created_at: now,
      updated_at: now
    }.merge(overrides)
  end

  def settle_order
    actor_id = SecureRandom.uuid
    now = Time.utc(2026, 11, 14, 10, 0, 0)
    order = create_order
    confirm_order_record(
      order_id: order.id,
      actor_id: actor_id,
      idempotency_key: "database-integrity-confirm-#{SecureRandom.uuid}",
      expected_version: order.lock_version,
      now: now
    )
    PaymentComposition.confirm_cash(
      order_id: order.id,
      actor_id: actor_id,
      amount: order.total_amount,
      currency_code: order.currency_code,
      idempotency_key: "database-integrity-payment-#{SecureRandom.uuid}",
      clock: -> { now + 1.minute }
    )
    order.reload
  end

  def insert_attempt(payment, **overrides)
    now = Time.utc(2026, 11, 14, 10, 1, 0)
    attributes = {
      id: SecureRandom.uuid,
      payment_id: payment.id,
      method: "cash",
      status: "succeeded",
      requested_amount: payment.target_amount,
      confirmed_amount: payment.target_amount,
      currency_code: payment.currency_code,
      idempotency_key: "database-integrity-attempt-#{SecureRandom.uuid}",
      confirmed_by_actor_id: SecureRandom.uuid,
      confirmed_at: now,
      failure_code: nil,
      created_at: now,
      updated_at: now
    }.merge(overrides)

    Payments::Infrastructure::Persistence::PaymentAttemptRecord.insert_all!([ attributes ])
  end

  def dispatch_attributes(order, payment:, branch_id: order.branch_id)
    now = Time.utc(2026, 11, 14, 10, 2, 0)
    {
      id: SecureRandom.uuid,
      order_id: order.id,
      payment_id: payment.id,
      branch_id: branch_id,
      status: "pending",
      idempotency_key: "database-integrity-dispatch-#{SecureRandom.uuid}",
      requested_at: now,
      created_at: now,
      updated_at: now
    }
  end

  def review_case_attributes(order:, payment:, attempt:)
    now = Time.utc(2026, 11, 14, 10, 3, 0)
    {
      id: SecureRandom.uuid,
      order_id: order.id,
      payment_id: payment.id,
      payment_attempt_id: attempt.id,
      kind: "late_success",
      status: "open",
      recorded_by_actor_id: SecureRandom.uuid,
      opened_at: now,
      created_at: now,
      updated_at: now
    }
  end

  def enforce_deferred_constraints!
    ActiveRecord::Base.connection.execute("SET CONSTRAINTS ALL IMMEDIATE")
  end

  def defer_constraints!
    ActiveRecord::Base.connection.execute("SET CONSTRAINTS ALL DEFERRED")
  end
end
