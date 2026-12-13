require "rails_helper"

RSpec.describe Inventory::Infrastructure::Persistence::ActiveRecordRepository do
  let(:repository) { described_class.new }
  let(:now) { Time.utc(2026, 12, 13, 8, 0, 0) }

  it "posts synthetic receiving, stocktake, approved recipe consumption and waste exactly once" do
    scope = create_scope
    material = repository.create_material(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_BEAN",
        name: "Synthetic test bean",
        material_kind: "ingredient",
        category: "synthetic_test_only",
        base_unit: "g",
        purchase_unit: "kg",
        purchase_to_base_factor: "1000",
        provenance_classification: "operator_verified",
        provenance_reference: "synthetic-test-evidence"
      },
      idempotency_key: "synthetic-material-create-0001",
      now: now
    ).first
    supplier = repository.create_supplier(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_SUPPLIER",
        name: "Synthetic test supplier",
        provenance_classification: "operator_verified"
      },
      idempotency_key: "synthetic-supplier-create-0001",
      now: now
    ).first

    receipt = repository.receive_goods(
      **scope,
      receipt_id: SecureRandom.uuid,
      line_ids: -> { SecureRandom.uuid },
      movement_ids: -> { SecureRandom.uuid },
      attributes: {
        supplier_id: supplier.fetch(:id),
        supplier_document_reference: "SYNTHETIC-DOC-1",
        received_at: now.iso8601,
        lines: [ {
          material_id: material.fetch(:id),
          received_quantity: "2",
          accepted_quantity: "2",
          rejected_quantity: "0",
          purchase_unit: "kg",
          actual_total_cost_vnd: "120000",
          cost_evidence_classification: "verified_actual",
          cost_evidence_reference: "SYNTHETIC-RECEIPT-1"
        } ]
      },
      idempotency_key: "synthetic-receipt-post-0001",
      now: now
    ).first

    expect(receipt.dig(:lines, 0, :normalized_base_quantity)).to eq("2000.0")
    expect(position(material).quantity.to_s("F")).to eq("2000.0")
    expect(position(material).average_unit_cost_vnd.to_s("F")).to eq("60.0")

    counted = repository.create_stocktake(
      **scope,
      stocktake_id: SecureRandom.uuid,
      line_ids: -> { SecureRandom.uuid },
      attributes: { lines: [ {
        material_id: material.fetch(:id), physical_quantity: "1900",
        verified_unit_cost_vnd: "60"
      } ] },
      idempotency_key: "synthetic-stocktake-count-0001",
      now: now + 60
    ).first
    posted = repository.post_stocktake(
      **scope,
      stocktake_id: counted.fetch(:id),
      reason: "Synthetic count variance",
      expected_version: counted.fetch(:version),
      movement_ids: -> { SecureRandom.uuid },
      idempotency_key: "synthetic-stocktake-post-0001",
      now: now + 120
    ).first
    expect(posted.fetch(:status)).to eq("posted")

    recipe = repository.create_recipe(
      **scope,
      id: SecureRandom.uuid,
      component_ids: -> { SecureRandom.uuid },
      attributes: {
        catalog_variant_id: SecureRandom.uuid,
        yield_quantity: "1",
        yield_unit: "each",
        servings_yield: "1",
        evidence_reference: "synthetic-test-formula",
        components: [ { material_id: material.fetch(:id), quantity: "20", unit: "g" } ]
      },
      idempotency_key: "synthetic-recipe-create-0001",
      now: now + 180
    ).first
    recipe = transition(scope, recipe, :submit, now + 200)
    recipe = transition(scope, recipe, :approve, now + 220)
    recipe = transition(scope, recipe, :activate, now + 240, effective_at: now + 240)

    consumption = repository.consume_preparation_item(
      **scope,
      ticket_id: SecureRandom.uuid,
      item_id: SecureRandom.uuid,
      order_id: SecureRandom.uuid,
      source_order_item_id: SecureRandom.uuid,
      catalog_variant_id: recipe.fetch(:catalog_variant_id),
      sold_quantity: 2,
      idempotency_key: "synthetic-consumption-post-0001",
      recognized_at: now + 300,
      consumption_id: SecureRandom.uuid,
      movement_ids: -> { SecureRandom.uuid },
      line_ids: -> { SecureRandom.uuid }
    )
    replay = repository.consume_preparation_item(
      **scope,
      ticket_id: SecureRandom.uuid,
      item_id: Inventory::Infrastructure::Persistence::ConsumptionRecord.last.preparation_item_id,
      order_id: SecureRandom.uuid,
      source_order_item_id: SecureRandom.uuid,
      catalog_variant_id: recipe.fetch(:catalog_variant_id),
      sold_quantity: 2,
      idempotency_key: "synthetic-consumption-retry-0001",
      recognized_at: now + 301,
      consumption_id: SecureRandom.uuid,
      movement_ids: -> { SecureRandom.uuid },
      line_ids: -> { SecureRandom.uuid }
    )
    expect(consumption).to include(status: "posted", replayed: false)
    expect(replay).to include(status: "posted", replayed: true)

    repository.record_waste(
      **scope,
      waste_id: SecureRandom.uuid,
      movement_id: SecureRandom.uuid,
      attributes: {
        material_id: material.fetch(:id), quantity: "10", unit: "g",
        reason_code: "preparation_error", explanation: "Synthetic test waste"
      },
      idempotency_key: "synthetic-waste-record-0001",
      now: now + 360
    )

    expect(position(material).quantity.to_s("F")).to eq("1850.0")
    expect(Inventory::Infrastructure::Persistence::MovementRecord.count).to eq(4)
    expect(Inventory::Infrastructure::Persistence::ConsumptionRecord.count).to eq(1)
    report = repository.cost_report(
      organization_id: scope.fetch(:organization_id),
      branch_id: scope.fetch(:branch_id),
      from: nil,
      to: nil
    )
    expect(report).to include(
      inventory_value_vnd: "111000.0",
      actual_consumption_cost_vnd: "2400.0",
      waste_cost_vnd: "600.0"
    )
  end

  it "keeps uninitialized and unvalued stock distinct from authoritative zero" do
    scope = create_scope
    material = repository.create_material(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_UNKNOWN",
        name: "Synthetic unknown stock",
        material_kind: "packaging",
        category: "synthetic_test_only",
        base_unit: "each",
        purchase_unit: "pack",
        purchase_to_base_factor: "10",
        provenance_classification: "pending_verification",
        provenance_reference: "synthetic-test-pending"
      },
      idempotency_key: "synthetic-material-create-unknown",
      now: now
    ).first

    workspace = repository.dashboard(
      organization_id: scope.fetch(:organization_id), branch_id: scope.fetch(:branch_id),
      from: nil, to: nil
    )
    expect(workspace.dig(:positions, 0)).to include(
      material_id: material.fetch(:id), state: "not_initialized", quantity: "0.0"
    )
    expect(repository.cost_report(
      organization_id: scope.fetch(:organization_id), branch_id: scope.fetch(:branch_id),
      from: nil, to: nil
    )).to include(inventory_value_vnd: nil, inventory_value_assurance: "missing_input")
  end

  it "preserves fully rejected receiving evidence without posting fictitious stock" do
    scope = create_scope
    material = repository.create_material(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_REJECTED",
        name: "Synthetic rejected material",
        material_kind: "ingredient",
        category: "synthetic_test_only",
        base_unit: "g",
        purchase_unit: "kg",
        purchase_to_base_factor: "1000",
        provenance_classification: "operator_verified",
        provenance_reference: "synthetic-test-evidence"
      },
      idempotency_key: "synthetic-material-create-rejected",
      now: now
    ).first
    supplier = repository.create_supplier(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_REJECT_SUPPLIER",
        name: "Synthetic rejected supplier",
        provenance_classification: "operator_verified"
      },
      idempotency_key: "synthetic-supplier-create-rejected",
      now: now
    ).first

    receipt = repository.receive_goods(
      **scope,
      receipt_id: SecureRandom.uuid,
      line_ids: -> { SecureRandom.uuid },
      movement_ids: -> { SecureRandom.uuid },
      attributes: {
        supplier_id: supplier.fetch(:id),
        received_at: now.iso8601,
        lines: [ {
          material_id: material.fetch(:id),
          received_quantity: "1",
          accepted_quantity: "0",
          rejected_quantity: "1",
          purchase_unit: "kg",
          cost_evidence_classification: "missing",
          condition_note: "Synthetic full rejection"
        } ]
      },
      idempotency_key: "synthetic-receipt-fully-rejected",
      now: now
    ).first

    expect(receipt.dig(:lines, 0)).to include(normalized_base_quantity: "0.0")
    expect(Inventory::Infrastructure::Persistence::GoodsReceiptLineRecord.last.movement_id).to be_nil
    expect(position(material)).to have_attributes(
      initialized: false, quantity: BigDecimal("0")
    )
    expect(Inventory::Infrastructure::Persistence::MovementRecord.count).to eq(0)
  end

  it "posts the stocktake cutoff variance without erasing a later receipt" do
    scope = create_scope
    material = repository.create_material(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_CUTOFF",
        name: "Synthetic cutoff material",
        material_kind: "ingredient",
        category: "synthetic_test_only",
        base_unit: "g",
        purchase_unit: "kg",
        purchase_to_base_factor: "1000",
        provenance_classification: "operator_verified",
        provenance_reference: "synthetic-cutoff-evidence"
      },
      idempotency_key: "synthetic-material-create-cutoff",
      now: now
    ).first
    supplier = repository.create_supplier(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_CUTOFF_SUPPLIER",
        name: "Synthetic cutoff supplier",
        provenance_classification: "operator_verified"
      },
      idempotency_key: "synthetic-supplier-create-cutoff",
      now: now
    ).first
    receive(scope, supplier, material, "1", "60000", "cutoff-before", now)
    counted = repository.create_stocktake(
      **scope,
      stocktake_id: SecureRandom.uuid,
      line_ids: -> { SecureRandom.uuid },
      attributes: { lines: [ {
        material_id: material.fetch(:id), physical_quantity: "900"
      } ] },
      idempotency_key: "synthetic-stocktake-count-cutoff",
      now: now + 60
    ).first
    receive(scope, supplier, material, "0.5", "30000", "cutoff-after", now + 120)

    repository.post_stocktake(
      **scope,
      stocktake_id: counted.fetch(:id),
      reason: "Synthetic cutoff variance",
      expected_version: counted.fetch(:version),
      movement_ids: -> { SecureRandom.uuid },
      idempotency_key: "synthetic-stocktake-post-cutoff",
      now: now + 180
    )

    expect(position(material).quantity.to_s("F")).to eq("1400.0")
    expect(Inventory::Infrastructure::Persistence::MovementRecord.order(:sequence_number)
      .pluck(:quantity_delta).map { |value| value.to_s("F") }).to eq(
        %w[1000.0 500.0 -100.0]
      )
  end

  it "resolves the Recipe version whose effective interval contains Preparation start" do
    scope = create_scope
    material = repository.create_material(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_INTERVAL",
        name: "Synthetic interval material",
        material_kind: "ingredient",
        category: "synthetic_test_only",
        base_unit: "g",
        purchase_unit: "kg",
        purchase_to_base_factor: "1000",
        provenance_classification: "operator_verified",
        provenance_reference: "synthetic-effective-interval"
      },
      idempotency_key: "synthetic-material-create-interval",
      now: now
    ).first
    supplier = repository.create_supplier(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_INTERVAL_SUPPLIER",
        name: "Synthetic interval supplier",
        provenance_classification: "operator_verified"
      },
      idempotency_key: "synthetic-supplier-create-interval",
      now: now
    ).first
    receive(scope, supplier, material, "1", "60000", "interval", now)
    variant_id = SecureRandom.uuid
    first_recipe = create_effective_recipe(
      scope, material, variant_id, quantity: "10", suffix: "interval-v1", at: now + 30
    )
    second_recipe = create_effective_recipe(
      scope, material, variant_id, quantity: "20", suffix: "interval-v2", at: now + 120,
      activation_command_at: now + 90
    )

    before_change = consume(scope, variant_id, recognized_at: now + 100, suffix: "before-change")
    after_change = consume(scope, variant_id, recognized_at: now + 130, suffix: "after-change")

    expect(before_change.fetch(:recipe_version_id)).to eq(first_recipe.fetch(:id))
    expect(after_change.fetch(:recipe_version_id)).to eq(second_recipe.fetch(:id))
    expect(Inventory::Infrastructure::Persistence::RecipeVersionRecord.find(first_recipe.fetch(:id))
      .superseded_at).to eq(now + 120)
    expect(position(material).quantity.to_s("F")).to eq("970.0")
  end

  it "paginates a large append-only movement history with a stable cursor" do
    scope = create_scope
    material = repository.create_material(
      **scope,
      id: SecureRandom.uuid,
      attributes: {
        code: "SYNTH_PAGE",
        name: "Synthetic paged material",
        material_kind: "packaging",
        category: "synthetic_test_only",
        base_unit: "each",
        purchase_unit: "each",
        purchase_to_base_factor: "1",
        provenance_classification: "operator_verified",
        provenance_reference: "synthetic-pagination-evidence"
      },
      idempotency_key: "synthetic-material-create-pagination",
      now: now
    ).first
    205.times do |index|
      Inventory::Infrastructure::Persistence::MovementRecord.create!(
        id: SecureRandom.uuid,
        organization_id: scope.fetch(:organization_id),
        branch_id: scope.fetch(:branch_id),
        inventory_material_id: material.fetch(:id),
        sequence_number: index + 1,
        movement_type: "receipt",
        quantity_delta: "1",
        base_unit: "each",
        balance_after: (index + 1).to_s,
        unit_cost_vnd: "100",
        total_cost_vnd: "100",
        valuation_status: "valued",
        source_type: "synthetic_pagination",
        source_id: SecureRandom.uuid,
        actor_id: scope.fetch(:actor_id),
        idempotency_key: "synthetic-pagination-movement-#{index}",
        effective_at: now + index,
        recorded_at: now + index
      )
    end

    first = repository.dashboard(
      organization_id: scope.fetch(:organization_id), branch_id: scope.fetch(:branch_id),
      from: nil, to: nil, movement_limit: 200
    )
    second = repository.dashboard(
      organization_id: scope.fetch(:organization_id), branch_id: scope.fetch(:branch_id),
      from: nil, to: nil, movement_limit: 200,
      movement_cursor: first.dig(:movement_page, :next_cursor)
    )

    expect(first.fetch(:movements).map { |item| item.fetch(:sequence_number) }).to eq((6..205).to_a.reverse)
    expect(first.dig(:movement_page, :next_cursor)).to be_present
    expect(second.fetch(:movements).map { |item| item.fetch(:sequence_number) }).to eq((1..5).to_a.reverse)
    expect(second.dig(:movement_page, :next_cursor)).to be_nil
  end

  private

  def create_scope
    organization = create(:organization_record)
    brand = create(:brand_record, organization: organization)
    branch = create(:branch_record, brand: brand)
    actor = create(:identity_user_record, organization_id: organization.id)
    { organization_id: organization.id, branch_id: branch.id, actor_id: actor.id }
  end

  def position(material)
    Inventory::Infrastructure::Persistence::PositionRecord.find_by!(
      inventory_material_id: material.fetch(:id)
    )
  end

  def receive(scope, supplier, material, purchase_quantity, total_cost, suffix, at)
    repository.receive_goods(
      **scope,
      receipt_id: SecureRandom.uuid,
      line_ids: -> { SecureRandom.uuid },
      movement_ids: -> { SecureRandom.uuid },
      attributes: {
        supplier_id: supplier.fetch(:id),
        received_at: at.iso8601,
        lines: [ {
          material_id: material.fetch(:id),
          received_quantity: purchase_quantity,
          accepted_quantity: purchase_quantity,
          rejected_quantity: "0",
          purchase_unit: "kg",
          actual_total_cost_vnd: total_cost,
          cost_evidence_classification: "verified_actual",
          cost_evidence_reference: "SYNTHETIC-#{suffix}"
        } ]
      },
      idempotency_key: "synthetic-receipt-#{suffix}",
      now: at
    )
  end

  def transition(scope, recipe, operation, at, effective_at: nil)
    repository.transition_recipe(
      **scope,
      recipe_id: recipe.fetch(:id),
      transition: operation,
      expected_version: recipe.fetch(:version),
      effective_at: effective_at,
      idempotency_key: "synthetic-recipe-#{recipe.fetch(:id)}-#{operation}-#{recipe.fetch(:version)}",
      now: at
    ).first
  end

  def create_effective_recipe(
    scope, material, variant_id, quantity:, suffix:, at:, activation_command_at: at
  )
    recipe = repository.create_recipe(
      **scope,
      id: SecureRandom.uuid,
      component_ids: -> { SecureRandom.uuid },
      attributes: {
        catalog_variant_id: variant_id,
        yield_quantity: "1",
        yield_unit: "each",
        servings_yield: "1",
        evidence_reference: "synthetic-#{suffix}",
        components: [ { material_id: material.fetch(:id), quantity: quantity, unit: "g" } ]
      },
      idempotency_key: "synthetic-recipe-create-#{suffix}",
      now: activation_command_at - 30
    ).first
    recipe = transition(scope, recipe, :submit, activation_command_at - 20)
    recipe = transition(scope, recipe, :approve, activation_command_at - 10)
    transition(scope, recipe, :activate, activation_command_at, effective_at: at)
  end

  def consume(scope, variant_id, recognized_at:, suffix:)
    repository.consume_preparation_item(
      **scope,
      ticket_id: SecureRandom.uuid,
      item_id: SecureRandom.uuid,
      order_id: SecureRandom.uuid,
      source_order_item_id: SecureRandom.uuid,
      catalog_variant_id: variant_id,
      sold_quantity: 1,
      idempotency_key: "synthetic-consumption-#{suffix}",
      recognized_at: recognized_at,
      consumption_id: SecureRandom.uuid,
      movement_ids: -> { SecureRandom.uuid },
      line_ids: -> { SecureRandom.uuid }
    )
  end
end
