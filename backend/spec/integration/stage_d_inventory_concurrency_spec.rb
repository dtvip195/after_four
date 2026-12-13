require "rails_helper"

RSpec.describe "Stage D Inventory concurrency", :concurrency do
  self.use_transactional_tests = false

  it "serializes concurrent receipts without losing quantity, valuation or ledger sequence" do
    organization = create(:organization_record)
    brand = create(:brand_record, organization: organization)
    branch = create(:branch_record, brand: brand)
    actor = create(:identity_user_record, organization_id: organization.id)
    repository = Inventory::Infrastructure::Persistence::ActiveRecordRepository.new
    scope = {
      organization_id: organization.id,
      branch_id: branch.id,
      actor_id: actor.id
    }
    material = repository.create_material(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_CONCURRENT_#{SecureRandom.hex(3).upcase}",
        name: "Synthetic concurrent material",
        material_kind: "ingredient",
        category: "synthetic_test_only",
        base_unit: "g",
        purchase_unit: "kg",
        purchase_to_base_factor: "1000",
        provenance_classification: "operator_verified",
        provenance_reference: "synthetic-concurrency-evidence"
      },
      idempotency_key: "synthetic-concurrency-material-#{SecureRandom.uuid}",
      now: Time.utc(2026, 12, 13, 9)
    ).first
    supplier = repository.create_supplier(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_CONCURRENT_#{SecureRandom.hex(3).upcase}",
        name: "Synthetic concurrent supplier",
        provenance_classification: "operator_verified"
      },
      idempotency_key: "synthetic-concurrency-supplier-#{SecureRandom.uuid}",
      now: Time.utc(2026, 12, 13, 9)
    ).first
    ready = Queue.new
    start = Queue.new

    threads = 2.times.map do |index|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          start.pop
          Inventory::Infrastructure::Persistence::ActiveRecordRepository.new.receive_goods(
            **scope,
            receipt_id: SecureRandom.uuid,
            line_ids: -> { SecureRandom.uuid },
            movement_ids: -> { SecureRandom.uuid },
            attributes: {
              supplier_id: supplier.fetch(:id),
              received_at: Time.utc(2026, 12, 13, 9, 1, index).iso8601,
              lines: [ {
                material_id: material.fetch(:id),
                received_quantity: "1",
                accepted_quantity: "1",
                rejected_quantity: "0",
                purchase_unit: "kg",
                actual_total_cost_vnd: "60000",
                cost_evidence_classification: "verified_actual",
                cost_evidence_reference: "SYNTH-CONCURRENT-#{index}"
              } ]
            },
            idempotency_key: "synthetic-concurrent-receipt-#{index}-#{SecureRandom.uuid}",
            now: Time.utc(2026, 12, 13, 9, 1, index)
          )
        end
      end
    end
    2.times { ready.pop }
    2.times { start << true }
    outcomes = threads.map(&:value)

    expect(outcomes).to all(be_an(Array))
    position = Inventory::Infrastructure::Persistence::PositionRecord.find_by!(
      branch_id: branch.id, inventory_material_id: material.fetch(:id)
    )
    expect(position.quantity.to_s("F")).to eq("2000.0")
    expect(position.average_unit_cost_vnd.to_s("F")).to eq("60.0")
    expect(Inventory::Infrastructure::Persistence::MovementRecord.where(branch_id: branch.id)
      .order(:sequence_number).pluck(:sequence_number)).to eq([ 1, 2 ])
  ensure
    cleanup_inventory_scope(
      organization_id: organization&.id,
      brand_id: brand&.id,
      branch_id: branch&.id,
      actor_id: actor&.id
    )
  end

  def cleanup_inventory_scope(organization_id:, brand_id:, branch_id:, actor_id:)
    return unless branch_id

    connection = ActiveRecord::Base.connection
    immutable_tables = %w[
      inventory_audit_events inventory_goods_receipt_lines inventory_goods_receipts
      inventory_movements
    ]
    immutable_tables.each do |table|
      connection.execute("ALTER TABLE #{table} DISABLE TRIGGER USER")
    end
    receipt_ids = Inventory::Infrastructure::Persistence::GoodsReceiptRecord
      .where(branch_id: branch_id).pluck(:id)
    Inventory::Infrastructure::Persistence::AuditEventRecord.where(branch_id: branch_id).delete_all
    Inventory::Infrastructure::Persistence::GoodsReceiptLineRecord
      .where(inventory_goods_receipt_id: receipt_ids).delete_all
    Inventory::Infrastructure::Persistence::MovementRecord.where(branch_id: branch_id).delete_all
    Inventory::Infrastructure::Persistence::GoodsReceiptRecord.where(branch_id: branch_id).delete_all
    Inventory::Infrastructure::Persistence::PositionRecord.where(branch_id: branch_id).delete_all
    Inventory::Infrastructure::Persistence::MaterialRecord.where(branch_id: branch_id).delete_all
    Inventory::Infrastructure::Persistence::SupplierRecord.where(branch_id: branch_id).delete_all
    %w[users branches brands organizations].each do |table|
      connection.execute("ALTER TABLE #{table} DISABLE TRIGGER ALL")
    end
    Identity::Infrastructure::Persistence::UserRecord.where(id: actor_id).delete_all
    Organization::Infrastructure::Persistence::BranchRecord.where(id: branch_id).delete_all
    Organization::Infrastructure::Persistence::BrandRecord.where(id: brand_id).delete_all
    Organization::Infrastructure::Persistence::OrganizationRecord.where(id: organization_id).delete_all
  ensure
    immutable_tables&.each do |table|
      connection&.execute("ALTER TABLE #{table} ENABLE TRIGGER USER")
    end
    %w[users branches brands organizations].each do |table|
      connection&.execute("ALTER TABLE #{table} ENABLE TRIGGER ALL")
    end
  end
end
