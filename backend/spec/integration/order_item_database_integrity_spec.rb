require "rails_helper"

RSpec.describe "Order Item database integrity" do
  let(:now) { Time.utc(2026, 12, 4, 10, 0, 0) }

  it "accepts one exact Draft item and rejects a line total not derived from unit price and quantity" do
    order = create_empty_draft

    expect do
      Orders::Infrastructure::Persistence::OrderItemRecord.transaction(requires_new: true) do
        Orders::Infrastructure::Persistence::OrderItemRecord.create!(
          item_attributes(order: order, quantity: 2, unit_price_amount: 40_000, line_total_amount: 80_000)
        )
        order.update!(total_amount: 80_000)
      end
    end.to change(Orders::Infrastructure::Persistence::OrderItemRecord, :count).by(1)

    expect do
      Orders::Infrastructure::Persistence::OrderItemRecord.insert_all!([ item_attributes(
        order: order,
        quantity: 2,
        unit_price_amount: 40_000,
        line_total_amount: 79_999
      ) ])
    end.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "requires an empty POS 2D Draft to retain a zero total" do
    order = create_empty_draft

    expect(order).to have_attributes(total_amount: 0, commercial_schema_version: 2)
    expect(order.order_item_records).to be_empty

    expect do
      order.update!(total_amount: 1)
      ApplicationRecord.connection.execute("SET CONSTRAINTS orders_enforce_item_contract IMMEDIATE")
    end.to raise_error(ActiveRecord::StatementInvalid, /order_item_contract/)
  end


  it "reconciles direct SQL updates and deletions against the owning Draft total" do
    order = create_empty_draft
    item = nil
    Orders::Infrastructure::Persistence::OrderItemRecord.transaction(requires_new: true) do
      item = Orders::Infrastructure::Persistence::OrderItemRecord.create!(
        item_attributes(order: order, quantity: 1, unit_price_amount: 55_000, line_total_amount: 55_000)
      )
      order.update!(total_amount: 55_000)
    end

    expect do
      Orders::Infrastructure::Persistence::OrderItemRecord.transaction(requires_new: true) do
        ApplicationRecord.connection.execute(<<~SQL)
          UPDATE public.order_items
             SET quantity = 2, line_total_amount = 110000
           WHERE id = '#{item.id}'::uuid
        SQL
        ApplicationRecord.connection.execute("SET CONSTRAINTS orders_enforce_item_contract IMMEDIATE")
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /order_item_contract/)

    expect do
      Orders::Infrastructure::Persistence::OrderItemRecord.transaction(requires_new: true) do
        ApplicationRecord.connection.execute(
          "DELETE FROM public.order_items WHERE id = '#{item.id}'::uuid"
        )
        ApplicationRecord.connection.execute("SET CONSTRAINTS orders_enforce_item_contract IMMEDIATE")
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /order_item_contract/)

    expect(item.reload).to have_attributes(quantity: 1, line_total_amount: 55_000)
    expect(order.reload.total_amount).to eq(55_000)
  end

  it "rejects Order Item reparenting at the database boundary" do
    source = create_empty_draft
    target = create_empty_draft
    item = nil
    Orders::Infrastructure::Persistence::OrderItemRecord.transaction(requires_new: true) do
      item = Orders::Infrastructure::Persistence::OrderItemRecord.create!(
        item_attributes(order: source, quantity: 1, unit_price_amount: 55_000, line_total_amount: 55_000)
      )
      source.update!(total_amount: 55_000)
    end

    expect do
      item.class.transaction(requires_new: true) { item.update_columns(order_id: target.id) }
    end
      .to raise_error(ActiveRecord::StatementInvalid, /order_item_order_immutable/)

    item.reload
    item.order_id = target.id
    expect(item).not_to be_valid
    expect(item.errors[:order_id]).to include("is immutable")
  end

  it "rejects modification or deletion of confirmed sold evidence" do
    order = create_empty_draft
    item = Orders::Infrastructure::Persistence::OrderItemRecord.create!(
      item_attributes(order: order, quantity: 1, unit_price_amount: 55_000, line_total_amount: 55_000)
    )
    order.update!(total_amount: 55_000)

    Orders::Infrastructure::Persistence::OrderRecord.transaction(requires_new: true) do
      item.update!(confirmed_at: now + 1)
      Payments::Infrastructure::Persistence::PaymentRecord.create!(
        order_id: order.id,
        target_amount: 55_000,
        currency_code: "VND",
        created_at: now + 1,
        updated_at: now + 1
      )
      order.update!(
        status: "confirmed",
        confirmation_idempotency_key: "confirm-item-integrity",
        confirmation_request_fingerprint: "d" * 64,
        confirmed_at: now + 1,
        payment_expires_at: now + 301
      )
    end

    expect { item.update!(quantity: 2, line_total_amount: 110_000) }
      .to raise_error(ActiveRecord::StatementInvalid, /order_item_sold_evidence_immutable/)
    expect { item.delete }
      .to raise_error(ActiveRecord::StatementInvalid, /order_item_sold_evidence_immutable/)
  end

  it "keeps operation receipts append-only" do
    order = create_empty_draft
    receipt = Orders::Infrastructure::Persistence::OrderOperationReceiptRecord.create!(
      branch_id: order.branch_id,
      order_id: order.id,
      operation_type: "draft_reprice",
      idempotency_key: "receipt-integrity-#{SecureRandom.uuid}",
      request_fingerprint: "f" * 64,
      result_order_version: order.lock_version,
      actor_id: SecureRandom.uuid,
      occurred_at: now
    )

    expect { receipt.update!(result_order_version: receipt.result_order_version + 1) }
      .to raise_error(ActiveRecord::StatementInvalid, /order_operation_receipt_immutable/)
    expect { receipt.delete }
      .to raise_error(ActiveRecord::StatementInvalid, /order_operation_receipt_immutable/)
  end

  private

  def create_empty_draft
    branch_id = SecureRandom.uuid
    ensure_order_branch_record(branch_id)
    Orders::Infrastructure::Persistence::OrderRecord.create!(
      id: SecureRandom.uuid,
      branch_id: branch_id,
      created_by_actor_id: SecureRandom.uuid,
      order_number: "AF-#{SecureRandom.hex(6).upcase}",
      channel: "takeaway",
      status: "draft",
      total_amount: 0,
      currency_code: "VND",
      commercial_schema_version: 2,
      creation_idempotency_key: "item-integrity-#{SecureRandom.uuid}",
      creation_request_fingerprint: "a" * 64,
      created_at: now,
      updated_at: now
    )
  end

  def item_attributes(order:, quantity:, unit_price_amount:, line_total_amount:)
    {
      id: SecureRandom.uuid,
      order_id: order.id,
      category_id: SecureRandom.uuid,
      category_name_snapshot: "Coffee",
      product_id: SecureRandom.uuid,
      product_name_snapshot: "Cold Brew",
      variant_id: SecureRandom.uuid,
      variant_name_snapshot: "Regular",
      modifier_snapshot: [],
      price_version_id: SecureRandom.uuid,
      publication_decision_reference: SecureRandom.uuid,
      unit_price_amount: unit_price_amount,
      quantity: quantity,
      line_total_amount: line_total_amount,
      currency_code: "VND",
      menu_revision: 1,
      quote_evaluated_at: now,
      quote_accepted_at: now,
      quote_evidence_fingerprint: "b" * 64,
      note: nil,
      confirmed_at: nil,
      created_at: now,
      updated_at: now
    }
  end
end
