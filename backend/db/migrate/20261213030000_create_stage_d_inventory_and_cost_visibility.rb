class CreateStageDInventoryAndCostVisibility < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '60s'"

    create_materials!
    create_suppliers!
    create_recipes!
    create_ledger!
    create_receiving!
    create_stocktakes!
    create_consumption_and_waste!
    create_audit_evidence!
    protect_history!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Stage D inventory, cost, count, consumption and provenance evidence is retained"
  end

  private

  def scoped_table(table)
    table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
    table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
  end

  def create_materials!
    create_table :inventory_materials, id: :uuid do |table|
      scoped_table(table)
      table.string :code, null: false, limit: 64
      table.string :name, null: false, limit: 160
      table.string :material_kind, null: false, limit: 32
      table.string :category, null: false, limit: 80
      table.string :base_unit, null: false, limit: 16
      table.string :purchase_unit, null: false, limit: 64
      table.decimal :purchase_to_base_factor, null: false, precision: 24, scale: 9
      table.uuid :catalog_variant_id
      table.boolean :active, null: false, default: true
      table.boolean :perishable, null: false, default: false
      table.boolean :lot_tracking_required, null: false, default: false
      table.integer :shelf_life_days
      table.string :storage_notes, limit: 500
      table.string :provenance_classification, null: false, limit: 48
      table.string :provenance_reference, null: false, limit: 200
      table.uuid :created_by_actor_id, null: false
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_foreign_key :inventory_materials, :users, column: :created_by_actor_id, on_delete: :restrict
    add_index :inventory_materials, [ :branch_id, :code ], unique: true,
      name: "uq_inventory_materials_branch_code"
    add_index :inventory_materials, [ :branch_id, :catalog_variant_id ], unique: true,
      where: "catalog_variant_id IS NOT NULL", name: "uq_inventory_materials_buy_variant"
    add_check_constraint :inventory_materials,
      "code ~ '^[A-Z0-9][A-Z0-9_-]{1,63}$' AND length(btrim(name)) BETWEEN 1 AND 160 AND " \
        "material_kind IN ('ingredient', 'buy_finished', 'packaging') AND " \
        "base_unit IN ('g', 'ml', 'each') AND purchase_to_base_factor > 0 AND " \
        "provenance_classification IN ('owner_verified', 'operator_verified', " \
        "'supplier_document', 'pending_verification') AND " \
        "(shelf_life_days IS NULL OR shelf_life_days > 0) AND " \
        "(material_kind = 'buy_finished' OR catalog_variant_id IS NULL)",
      name: "inventory_materials_shape"
  end

  def create_suppliers!
    create_table :inventory_suppliers, id: :uuid do |table|
      scoped_table(table)
      table.string :code, null: false, limit: 64
      table.string :name, null: false, limit: 160
      table.string :document_reference, limit: 200
      table.string :provenance_classification, null: false, limit: 48
      table.boolean :active, null: false, default: true
      table.uuid :created_by_actor_id, null: false
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_foreign_key :inventory_suppliers, :users, column: :created_by_actor_id, on_delete: :restrict
    add_index :inventory_suppliers, [ :branch_id, :code ], unique: true,
      name: "uq_inventory_suppliers_branch_code"
    add_check_constraint :inventory_suppliers,
      "code ~ '^[A-Z0-9][A-Z0-9_-]{1,63}$' AND length(btrim(name)) BETWEEN 1 AND 160 AND " \
        "provenance_classification IN ('owner_verified', 'operator_verified', " \
        "'supplier_document', 'pending_verification')",
      name: "inventory_suppliers_shape"
  end

  def create_recipes!
    create_table :inventory_recipe_versions, id: :uuid do |table|
      scoped_table(table)
      table.uuid :catalog_variant_id, null: false
      table.integer :version_number, null: false
      table.string :status, null: false, limit: 24
      table.decimal :yield_quantity, null: false, precision: 24, scale: 9
      table.string :yield_unit, null: false, limit: 16
      table.decimal :servings_yield, null: false, precision: 18, scale: 6
      table.string :evidence_reference, null: false, limit: 200
      table.uuid :created_by_actor_id, null: false
      table.uuid :submitted_by_actor_id
      table.uuid :approved_by_actor_id
      table.timestamp :submitted_at, precision: 6
      table.timestamp :approved_at, precision: 6
      table.timestamp :effective_at, precision: 6
      table.timestamp :superseded_at, precision: 6
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    %i[created_by_actor_id submitted_by_actor_id approved_by_actor_id].each do |column|
      add_foreign_key :inventory_recipe_versions, :users, column: column, on_delete: :restrict
    end
    add_index :inventory_recipe_versions, [ :branch_id, :catalog_variant_id, :version_number ],
      unique: true, name: "uq_inventory_recipe_versions_identity"
    add_index :inventory_recipe_versions, [ :branch_id, :catalog_variant_id ],
      unique: true, where: "status = 'effective'", name: "uq_inventory_recipe_versions_effective"
    add_check_constraint :inventory_recipe_versions,
      "version_number > 0 AND yield_quantity > 0 AND servings_yield > 0 " \
        "AND yield_unit IN ('g', 'ml', 'each') AND " \
        "status IN ('draft', 'submitted', 'approved', 'effective', 'superseded', 'withdrawn', 'rejected') AND " \
        "length(btrim(evidence_reference)) BETWEEN 1 AND 200 AND " \
        "((status = 'draft' AND submitted_by_actor_id IS NULL AND approved_by_actor_id IS NULL " \
        "AND submitted_at IS NULL AND approved_at IS NULL AND effective_at IS NULL) OR " \
        "(status = 'submitted' AND submitted_by_actor_id IS NOT NULL AND submitted_at IS NOT NULL " \
        "AND approved_by_actor_id IS NULL AND approved_at IS NULL AND effective_at IS NULL) OR " \
        "(status = 'approved' AND submitted_by_actor_id IS NOT NULL AND submitted_at IS NOT NULL " \
        "AND approved_by_actor_id IS NOT NULL AND approved_at IS NOT NULL AND effective_at IS NULL) OR " \
        "(status = 'effective' AND approved_by_actor_id IS NOT NULL AND approved_at IS NOT NULL " \
        "AND effective_at IS NOT NULL AND superseded_at IS NULL) OR " \
        "(status = 'superseded' AND effective_at IS NOT NULL AND superseded_at IS NOT NULL) OR " \
        "status IN ('withdrawn', 'rejected'))",
      name: "inventory_recipe_versions_lifecycle"

    create_table :inventory_recipe_components, id: :uuid do |table|
      table.references :inventory_recipe_version, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :inventory_material, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.decimal :quantity, null: false, precision: 24, scale: 9
      table.string :unit, null: false, limit: 16
      table.decimal :base_quantity, null: false, precision: 24, scale: 9
      table.string :base_unit, null: false, limit: 16
      table.timestamp :created_at, null: false, precision: 6
    end
    add_index :inventory_recipe_components,
      [ :inventory_recipe_version_id, :inventory_material_id ], unique: true,
      name: "uq_inventory_recipe_components_material"
    add_check_constraint :inventory_recipe_components,
      "quantity > 0 AND base_quantity > 0 AND unit IN ('g', 'kg', 'ml', 'l', 'each') " \
        "AND base_unit IN ('g', 'ml', 'each')",
      name: "inventory_recipe_components_shape"
  end

  def create_ledger!
    create_table :inventory_positions, id: :uuid do |table|
      scoped_table(table)
      table.references :inventory_material, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.string :base_unit, null: false, limit: 16
      table.decimal :quantity, null: false, precision: 24, scale: 9, default: 0
      table.decimal :average_unit_cost_vnd, precision: 24, scale: 9
      table.boolean :initialized, null: false, default: false
      table.bigint :movement_sequence, null: false, default: 0
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_index :inventory_positions, [ :branch_id, :inventory_material_id ], unique: true,
      name: "uq_inventory_positions_material"
    add_check_constraint :inventory_positions,
      "base_unit IN ('g', 'ml', 'each') AND quantity >= 0 AND " \
        "(average_unit_cost_vnd IS NULL OR average_unit_cost_vnd >= 0) AND " \
        "movement_sequence >= 0 AND (initialized OR quantity = 0)",
      name: "inventory_positions_shape"

    create_table :inventory_movements, id: :uuid do |table|
      scoped_table(table)
      table.references :inventory_material, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.bigint :sequence_number, null: false
      table.string :movement_type, null: false, limit: 32
      table.decimal :quantity_delta, null: false, precision: 24, scale: 9
      table.string :base_unit, null: false, limit: 16
      table.decimal :balance_after, null: false, precision: 24, scale: 9
      table.decimal :unit_cost_vnd, precision: 24, scale: 9
      table.decimal :total_cost_vnd, precision: 24, scale: 2
      table.string :valuation_status, null: false, limit: 24
      table.string :source_type, null: false, limit: 48
      table.uuid :source_id, null: false
      table.uuid :reversal_of_movement_id
      table.uuid :actor_id, null: false
      table.string :reason, limit: 500
      table.string :idempotency_key, null: false, limit: 200
      table.timestamp :effective_at, null: false, precision: 6
      table.timestamp :recorded_at, null: false, precision: 6
    end
    add_foreign_key :inventory_movements, :inventory_movements,
      column: :reversal_of_movement_id, on_delete: :restrict
    add_foreign_key :inventory_movements, :users, column: :actor_id, on_delete: :restrict
    add_index :inventory_movements, [ :branch_id, :inventory_material_id, :sequence_number ],
      unique: true, name: "uq_inventory_movements_sequence"
    add_index :inventory_movements, [ :branch_id, :idempotency_key ], unique: true,
      name: "uq_inventory_movements_request"
    add_index :inventory_movements, [ :branch_id, :recorded_at, :id ],
      name: "ix_inventory_movements_history"
    add_check_constraint :inventory_movements,
      "movement_type IN ('opening_count', 'receipt', 'consumption', 'waste', " \
        "'stocktake_adjustment', 'correction', 'reversal') AND quantity_delta <> 0 AND " \
        "base_unit IN ('g', 'ml', 'each') AND balance_after >= 0 AND " \
        "valuation_status IN ('valued', 'unvalued') AND " \
        "((valuation_status = 'valued' AND unit_cost_vnd IS NOT NULL AND total_cost_vnd IS NOT NULL) " \
        "OR (valuation_status = 'unvalued' AND unit_cost_vnd IS NULL AND total_cost_vnd IS NULL))",
      name: "inventory_movements_shape"
  end

  def create_receiving!
    create_table :inventory_goods_receipts, id: :uuid do |table|
      scoped_table(table)
      table.references :inventory_supplier, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.string :supplier_document_reference, limit: 200
      table.string :status, null: false, limit: 24
      table.uuid :received_by_actor_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.timestamp :received_at, null: false, precision: 6
      table.timestamp :posted_at, precision: 6
      table.timestamps null: false
    end
    add_foreign_key :inventory_goods_receipts, :users,
      column: :received_by_actor_id, on_delete: :restrict
    add_index :inventory_goods_receipts, [ :branch_id, :idempotency_key ], unique: true,
      name: "uq_inventory_goods_receipts_request"
    add_check_constraint :inventory_goods_receipts,
      "status IN ('posted') AND posted_at IS NOT NULL",
      name: "inventory_goods_receipts_lifecycle"

    create_table :inventory_goods_receipt_lines, id: :uuid do |table|
      table.references :inventory_goods_receipt, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :inventory_material, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.decimal :received_quantity, null: false, precision: 24, scale: 9
      table.decimal :accepted_quantity, null: false, precision: 24, scale: 9
      table.decimal :rejected_quantity, null: false, precision: 24, scale: 9, default: 0
      table.string :purchase_unit, null: false, limit: 64
      table.decimal :normalized_base_quantity, null: false, precision: 24, scale: 9
      table.string :base_unit, null: false, limit: 16
      table.decimal :actual_total_cost_vnd, precision: 24, scale: 2
      table.string :cost_evidence_classification, null: false, limit: 32
      table.string :cost_evidence_reference, limit: 200
      table.string :lot_reference, limit: 120
      table.date :expires_on
      table.string :condition_note, limit: 500
      table.uuid :movement_id
      table.timestamp :created_at, null: false, precision: 6
    end
    add_foreign_key :inventory_goods_receipt_lines, :inventory_movements,
      column: :movement_id, on_delete: :restrict
    add_index :inventory_goods_receipt_lines,
      [ :inventory_goods_receipt_id, :inventory_material_id ], unique: true,
      name: "uq_inventory_receipt_lines_material"
    add_check_constraint :inventory_goods_receipt_lines,
      "received_quantity > 0 AND accepted_quantity >= 0 AND rejected_quantity >= 0 AND " \
        "received_quantity = accepted_quantity + rejected_quantity AND normalized_base_quantity >= 0 AND " \
        "base_unit IN ('g', 'ml', 'each') AND " \
        "cost_evidence_classification IN ('verified_actual', 'missing') AND " \
        "((cost_evidence_classification = 'verified_actual' AND actual_total_cost_vnd IS NOT NULL " \
        "AND actual_total_cost_vnd >= 0 AND accepted_quantity > 0 " \
        "AND cost_evidence_reference IS NOT NULL) OR " \
        "(cost_evidence_classification = 'missing' AND actual_total_cost_vnd IS NULL))",
      name: "inventory_goods_receipt_lines_shape"
  end

  def create_stocktakes!
    create_table :inventory_stocktakes, id: :uuid do |table|
      scoped_table(table)
      table.string :status, null: false, limit: 24
      table.timestamp :cutoff_at, null: false, precision: 6
      table.uuid :counted_by_actor_id, null: false
      table.uuid :approved_by_actor_id
      table.string :reason, limit: 500
      table.string :create_idempotency_key, null: false, limit: 200
      table.string :post_idempotency_key, limit: 200
      table.timestamp :counted_at, null: false, precision: 6
      table.timestamp :posted_at, precision: 6
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_foreign_key :inventory_stocktakes, :users, column: :counted_by_actor_id, on_delete: :restrict
    add_foreign_key :inventory_stocktakes, :users, column: :approved_by_actor_id, on_delete: :restrict
    add_index :inventory_stocktakes, [ :branch_id, :create_idempotency_key ], unique: true,
      name: "uq_inventory_stocktakes_create"
    add_index :inventory_stocktakes, [ :branch_id, :post_idempotency_key ], unique: true,
      where: "post_idempotency_key IS NOT NULL", name: "uq_inventory_stocktakes_post"
    add_check_constraint :inventory_stocktakes,
      "(status = 'counted' AND approved_by_actor_id IS NULL AND posted_at IS NULL " \
        "AND post_idempotency_key IS NULL) OR " \
        "(status = 'posted' AND approved_by_actor_id IS NOT NULL AND posted_at IS NOT NULL " \
        "AND post_idempotency_key IS NOT NULL AND reason IS NOT NULL " \
        "AND length(btrim(reason)) BETWEEN 1 AND 500)",
      name: "inventory_stocktakes_lifecycle"

    create_table :inventory_stocktake_lines, id: :uuid do |table|
      table.references :inventory_stocktake, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :inventory_material, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.decimal :book_quantity, precision: 24, scale: 9
      table.bigint :book_movement_sequence, null: false
      table.decimal :physical_quantity, null: false, precision: 24, scale: 9
      table.decimal :variance_quantity, precision: 24, scale: 9
      table.string :base_unit, null: false, limit: 16
      table.decimal :verified_unit_cost_vnd, precision: 24, scale: 9
      table.timestamp :created_at, null: false, precision: 6
    end
    add_index :inventory_stocktake_lines,
      [ :inventory_stocktake_id, :inventory_material_id ], unique: true,
      name: "uq_inventory_stocktake_lines_material"
    add_check_constraint :inventory_stocktake_lines,
      "physical_quantity >= 0 AND book_movement_sequence >= 0 AND " \
        "(book_quantity IS NULL OR book_quantity >= 0) AND " \
        "base_unit IN ('g', 'ml', 'each') AND " \
        "(verified_unit_cost_vnd IS NULL OR verified_unit_cost_vnd >= 0)",
      name: "inventory_stocktake_lines_shape"
  end

  def create_consumption_and_waste!
    create_table :inventory_consumptions, id: :uuid do |table|
      scoped_table(table)
      table.uuid :preparation_ticket_id, null: false
      table.uuid :preparation_item_id, null: false
      table.uuid :source_order_id, null: false
      table.uuid :source_order_item_id, null: false
      table.uuid :catalog_variant_id, null: false
      table.integer :sold_quantity, null: false
      table.references :inventory_recipe_version, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.uuid :actor_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.string :status, null: false, limit: 32
      table.string :failure_code, limit: 64
      table.timestamp :recognized_at, null: false, precision: 6
    end
    add_foreign_key :inventory_consumptions, :users, column: :actor_id, on_delete: :restrict
    add_index :inventory_consumptions, [ :branch_id, :preparation_item_id ], unique: true,
      name: "uq_inventory_consumptions_preparation_item"
    add_index :inventory_consumptions, [ :branch_id, :idempotency_key ], unique: true,
      name: "uq_inventory_consumptions_request"
    add_check_constraint :inventory_consumptions,
      "sold_quantity > 0 AND ((status = 'posted' AND failure_code IS NULL) OR " \
        "(status = 'intervention_required' AND failure_code IS NOT NULL))",
      name: "inventory_consumptions_lifecycle"

    create_table :inventory_consumption_lines, id: :uuid do |table|
      table.references :inventory_consumption, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :inventory_material, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.decimal :quantity, null: false, precision: 24, scale: 9
      table.string :base_unit, null: false, limit: 16
      table.decimal :unit_cost_vnd, precision: 24, scale: 9
      table.decimal :total_cost_vnd, precision: 24, scale: 2
      table.uuid :movement_id, null: false
      table.timestamp :created_at, null: false, precision: 6
    end
    add_foreign_key :inventory_consumption_lines, :inventory_movements,
      column: :movement_id, on_delete: :restrict
    add_index :inventory_consumption_lines,
      [ :inventory_consumption_id, :inventory_material_id ], unique: true,
      name: "uq_inventory_consumption_lines_material"
    add_check_constraint :inventory_consumption_lines,
      "quantity > 0 AND base_unit IN ('g', 'ml', 'each') AND " \
        "((unit_cost_vnd IS NULL AND total_cost_vnd IS NULL) OR " \
        "(unit_cost_vnd IS NOT NULL AND unit_cost_vnd >= 0 AND total_cost_vnd IS NOT NULL " \
        "AND total_cost_vnd >= 0))",
      name: "inventory_consumption_lines_shape"

    create_table :inventory_waste_events, id: :uuid do |table|
      scoped_table(table)
      table.references :inventory_material, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.string :reason_code, null: false, limit: 32
      table.string :explanation, null: false, limit: 500
      table.decimal :quantity, null: false, precision: 24, scale: 9
      table.string :base_unit, null: false, limit: 16
      table.uuid :related_preparation_item_id
      table.uuid :related_stocktake_id
      table.uuid :recorded_by_actor_id, null: false
      table.uuid :movement_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.timestamp :occurred_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_foreign_key :inventory_waste_events, :users,
      column: :recorded_by_actor_id, on_delete: :restrict
    add_foreign_key :inventory_waste_events, :inventory_movements,
      column: :movement_id, on_delete: :restrict
    add_foreign_key :inventory_waste_events, :inventory_stocktakes,
      column: :related_stocktake_id, on_delete: :restrict
    add_index :inventory_waste_events, [ :branch_id, :idempotency_key ], unique: true,
      name: "uq_inventory_waste_events_request"
    add_check_constraint :inventory_waste_events,
      "reason_code IN ('expired_spoiled', 'preparation_error', 'dropped_damaged', " \
        "'remake', 'stocktake_discrepancy', 'other') AND quantity > 0 AND " \
        "base_unit IN ('g', 'ml', 'each') AND length(btrim(explanation)) BETWEEN 1 AND 500",
      name: "inventory_waste_events_shape"
  end

  def create_audit_evidence!
    create_table :inventory_audit_events, id: :uuid do |table|
      scoped_table(table)
      table.string :event_type, null: false, limit: 64
      table.string :subject_type, null: false, limit: 64
      table.uuid :subject_id, null: false
      table.uuid :actor_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.jsonb :metadata, null: false, default: {}
      table.timestamp :occurred_at, null: false, precision: 6
    end
    add_foreign_key :inventory_audit_events, :users, column: :actor_id, on_delete: :restrict
    add_index :inventory_audit_events, [ :branch_id, :event_type, :idempotency_key ],
      unique: true, name: "uq_inventory_audit_events_request"
    add_index :inventory_audit_events, [ :branch_id, :subject_type, :subject_id, :occurred_at ],
      name: "ix_inventory_audit_events_subject"
    add_check_constraint :inventory_audit_events,
      "jsonb_typeof(metadata) = 'object'",
      name: "inventory_audit_events_metadata"
  end

  def protect_history!
    execute <<~SQL
      CREATE FUNCTION public.protect_stage_d_history()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Stage D inventory evidence is append-only'
          USING ERRCODE = '42501';
      END;
      $function$;

      CREATE TRIGGER inventory_movements_immutable
        BEFORE UPDATE OR DELETE ON public.inventory_movements
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_d_history();
      CREATE TRIGGER inventory_goods_receipts_immutable
        BEFORE UPDATE OR DELETE ON public.inventory_goods_receipts
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_d_history();
      CREATE TRIGGER inventory_goods_receipt_lines_immutable
        BEFORE UPDATE OR DELETE ON public.inventory_goods_receipt_lines
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_d_history();
      CREATE TRIGGER inventory_stocktake_lines_immutable
        BEFORE UPDATE OR DELETE ON public.inventory_stocktake_lines
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_d_history();
      CREATE TRIGGER inventory_consumptions_immutable
        BEFORE UPDATE OR DELETE ON public.inventory_consumptions
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_d_history();
      CREATE TRIGGER inventory_consumption_lines_immutable
        BEFORE UPDATE OR DELETE ON public.inventory_consumption_lines
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_d_history();
      CREATE TRIGGER inventory_waste_events_immutable
        BEFORE UPDATE OR DELETE ON public.inventory_waste_events
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_d_history();
      CREATE TRIGGER inventory_audit_events_immutable
        BEFORE UPDATE OR DELETE ON public.inventory_audit_events
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_d_history();

      REVOKE ALL ON TABLE public.inventory_movements,
        public.inventory_goods_receipts, public.inventory_goods_receipt_lines,
        public.inventory_stocktake_lines, public.inventory_consumptions,
        public.inventory_consumption_lines, public.inventory_waste_events,
        public.inventory_audit_events FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.protect_stage_d_history() FROM PUBLIC;
    SQL
  end
end
