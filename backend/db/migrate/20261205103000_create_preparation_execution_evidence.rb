require Rails.root.join(
  "app/contexts/platform/audit_evidence/infrastructure/preparation_ticket_registrations"
)

class CreatePreparationExecutionEvidence < ActiveRecord::Migration[8.1]
  def up
    create_table :preparation_execution_receipts, id: :uuid do |table|
      table.uuid :organization_id, null: false
      table.uuid :branch_id, null: false
      table.uuid :preparation_ticket_id, null: false
      table.uuid :preparation_item_id
      table.string :operation_type, null: false, limit: 32
      table.string :idempotency_key, null: false, limit: 200
      table.string :request_fingerprint, null: false, limit: 64
      table.integer :result_ticket_version, null: false
      table.jsonb :result_snapshot, null: false
      table.uuid :actor_id, null: false
      table.timestamp :occurred_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_index :preparation_execution_receipts,
      [ :preparation_ticket_id, :operation_type, :idempotency_key ],
      unique: true,
      name: "index_preparation_execution_receipts_on_semantic_key"
    add_index :preparation_execution_receipts, :preparation_item_id,
      name: "index_preparation_execution_receipts_on_item"
    add_foreign_key :preparation_execution_receipts, :organizations, on_delete: :restrict
    add_foreign_key :preparation_execution_receipts, :branches, on_delete: :restrict
    add_foreign_key :preparation_execution_receipts, :preparation_tickets,
      column: :preparation_ticket_id,
      on_delete: :restrict
    add_foreign_key :preparation_execution_receipts, :preparation_items,
      column: :preparation_item_id,
      on_delete: :restrict
    add_foreign_key :preparation_execution_receipts, :users,
      column: :actor_id,
      on_delete: :restrict
    add_check_constraint :preparation_execution_receipts,
      "operation_type IN ('item_start', 'item_complete', 'ticket_complete')",
      name: "preparation_execution_receipts_operation_allowed"
    add_check_constraint :preparation_execution_receipts,
      <<~SQL.squish,
        (operation_type IN ('item_start', 'item_complete') AND preparation_item_id IS NOT NULL)
        OR (operation_type = 'ticket_complete' AND preparation_item_id IS NULL)
      SQL
      name: "preparation_execution_receipts_target_shape"
    add_check_constraint :preparation_execution_receipts,
      "idempotency_key COLLATE \"C\" ~ '^[!-~]{16,200}$'",
      name: "preparation_execution_receipts_idempotency_format"
    add_check_constraint :preparation_execution_receipts,
      "request_fingerprint ~ '^[0-9a-f]{64}$'",
      name: "preparation_execution_receipts_fingerprint_format"
    add_check_constraint :preparation_execution_receipts,
      "result_ticket_version > 0",
      name: "preparation_execution_receipts_version_positive"
    add_check_constraint :preparation_execution_receipts,
      "jsonb_typeof(result_snapshot) = 'object'",
      name: "preparation_execution_receipts_snapshot_object"
    add_check_constraint :preparation_execution_receipts,
      "isfinite(occurred_at)",
      name: "preparation_execution_receipts_occurred_at_finite"

    execute <<~SQL
      CREATE FUNCTION public.validate_preparation_execution_receipt_insert()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        v_ticket public.preparation_tickets%ROWTYPE;
        v_item public.preparation_items%ROWTYPE;
        v_snapshot_item jsonb;
      BEGIN
        SELECT * INTO STRICT v_ticket
          FROM public.preparation_tickets
         WHERE id = NEW.preparation_ticket_id;

        IF v_ticket.organization_id IS DISTINCT FROM NEW.organization_id
           OR v_ticket.branch_id IS DISTINCT FROM NEW.branch_id
           OR v_ticket.lock_version IS DISTINCT FROM NEW.result_ticket_version
           OR NEW.result_snapshot->>'id' IS DISTINCT FROM NEW.preparation_ticket_id::text
           OR NEW.result_snapshot->>'branch_id' IS DISTINCT FROM NEW.branch_id::text
           OR NEW.result_snapshot->>'order_id' IS DISTINCT FROM v_ticket.order_id::text
           OR NEW.result_snapshot->>'status' IS DISTINCT FROM v_ticket.status
           OR NEW.result_snapshot->>'lock_version' IS DISTINCT FROM NEW.result_ticket_version::text
           OR jsonb_typeof(NEW.result_snapshot->'items') IS DISTINCT FROM 'array'
           OR jsonb_array_length(NEW.result_snapshot->'items') IS DISTINCT FROM (
             SELECT count(*)::integer FROM public.preparation_items
              WHERE preparation_ticket_id = NEW.preparation_ticket_id
           ) THEN
          RAISE EXCEPTION 'preparation_execution_receipt_ticket_mismatch'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_ticket_match';
        END IF;

        IF NOT EXISTS (
          SELECT 1 FROM public.users
           WHERE id = NEW.actor_id AND organization_id = NEW.organization_id
        ) THEN
          RAISE EXCEPTION 'preparation_execution_receipt_actor_scope_mismatch'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_actor_scope';
        END IF;

        IF NEW.operation_type IN ('item_start', 'item_complete') THEN
          SELECT * INTO STRICT v_item
            FROM public.preparation_items
           WHERE id = NEW.preparation_item_id
             AND preparation_ticket_id = NEW.preparation_ticket_id;
          SELECT value INTO STRICT v_snapshot_item
            FROM jsonb_array_elements(NEW.result_snapshot->'items')
           WHERE value->>'id' = NEW.preparation_item_id::text;
          IF v_snapshot_item->>'status' IS DISTINCT FROM v_item.status
             OR (NEW.operation_type = 'item_start' AND v_item.status <> 'in_progress')
             OR (NEW.operation_type = 'item_complete' AND v_item.status <> 'completed')
             OR v_ticket.status <> 'in_progress' THEN
            RAISE EXCEPTION 'preparation_execution_receipt_item_mismatch'
              USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_item_match';
          END IF;
        ELSIF v_ticket.status <> 'completed' THEN
          RAISE EXCEPTION 'preparation_execution_receipt_completion_mismatch'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_completion_match';
        END IF;

        RETURN NEW;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'preparation_execution_receipt_evidence_missing'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_evidence_match';
      END;
      $function$;

      CREATE TRIGGER preparation_execution_receipts_validate_insert
      BEFORE INSERT ON public.preparation_execution_receipts
      FOR EACH ROW EXECUTE FUNCTION public.validate_preparation_execution_receipt_insert();

      CREATE FUNCTION public.protect_preparation_execution_receipt()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'preparation_execution_receipt_immutable'
          USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_immutable';
      END;
      $function$;

      CREATE TRIGGER preparation_execution_receipts_reject_mutation
      BEFORE UPDATE OR DELETE ON public.preparation_execution_receipts
      FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_execution_receipt();

      REVOKE ALL ON TABLE public.preparation_execution_receipts FROM PUBLIC;
    SQL

    execute Platform::AuditEvidence::Infrastructure::PreparationTicketRegistrations
      .human_catalog_insert_sql(catalog_table: "public.organization_audit_event_catalog")
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Preparation execution receipts and immutable Audit registrations must be retained"
  end
end
