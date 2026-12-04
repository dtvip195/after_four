class CreatePos2ePreparationFoundation < ActiveRecord::Migration[8.1]
  def up
    create_table :preparation_tickets, id: :uuid do |table|
      table.uuid :preparation_dispatch_id, null: false
      table.uuid :order_id, null: false
      table.uuid :organization_id, null: false
      table.uuid :branch_id, null: false
      table.string :order_number_snapshot, null: false, limit: 64
      table.string :source_snapshot_fingerprint, null: false, limit: 64
      table.string :status, null: false, limit: 20, default: "queued"
      table.timestamp :accepted_at, null: false, precision: 6
      table.timestamp :started_at, precision: 6
      table.uuid :completed_by_actor_id
      table.timestamp :completed_at, precision: 6
      table.integer :lock_version, null: false, default: 0
      table.timestamps precision: 6
    end
    add_index :preparation_tickets, :preparation_dispatch_id,
      unique: true,
      name: "index_preparation_tickets_on_dispatch_id"
    add_index :preparation_tickets, [ :id, :order_id ],
      unique: true,
      name: "index_preparation_tickets_on_identity_scope"
    add_index :preparation_tickets, [ :branch_id, :status, :accepted_at, :id ],
      name: "index_preparation_tickets_on_branch_queue"
    add_foreign_key :preparation_tickets, :organizations, on_delete: :restrict
    add_foreign_key :preparation_tickets, :branches, on_delete: :restrict
    add_foreign_key :preparation_tickets, :preparation_dispatches,
      column: :preparation_dispatch_id,
      on_delete: :restrict
    add_foreign_key :preparation_tickets, :users,
      column: :completed_by_actor_id,
      on_delete: :restrict
    add_check_constraint :preparation_tickets,
      "char_length(btrim(order_number_snapshot)) BETWEEN 1 AND 64",
      name: "preparation_tickets_order_number_present"
    add_check_constraint :preparation_tickets,
      "source_snapshot_fingerprint ~ '^[0-9a-f]{64}$'",
      name: "preparation_tickets_source_fingerprint_format"
    add_check_constraint :preparation_tickets,
      "status IN ('queued', 'in_progress', 'completed')",
      name: "preparation_tickets_status_allowed"
    add_check_constraint :preparation_tickets,
      "lock_version >= 0",
      name: "preparation_tickets_lock_version_nonnegative"
    add_check_constraint :preparation_tickets,
      <<~SQL.squish,
        (status = 'queued' AND started_at IS NULL
          AND completed_by_actor_id IS NULL AND completed_at IS NULL)
        OR (status = 'in_progress' AND started_at IS NOT NULL
          AND completed_by_actor_id IS NULL AND completed_at IS NULL)
        OR (status = 'completed' AND started_at IS NOT NULL
          AND completed_by_actor_id IS NOT NULL AND completed_at IS NOT NULL)
      SQL
      name: "preparation_tickets_lifecycle_shape"

    create_table :preparation_items, id: :uuid do |table|
      table.uuid :preparation_ticket_id, null: false
      table.uuid :order_id, null: false
      table.uuid :source_order_item_id, null: false
      table.uuid :product_id, null: false
      table.string :product_name_snapshot, null: false, limit: 200
      table.uuid :variant_id, null: false
      table.string :variant_name_snapshot, null: false, limit: 150
      table.jsonb :modifier_snapshot, null: false, default: []
      table.timestamp :source_confirmed_at, null: false, precision: 6
      table.uuid :source_price_version_id, null: false
      table.uuid :source_publication_decision_reference, null: false
      table.string :source_quote_evidence_fingerprint, null: false, limit: 64
      table.integer :quantity, null: false
      table.text :note
      table.string :status, null: false, limit: 20, default: "queued"
      table.uuid :started_by_actor_id
      table.timestamp :started_at, precision: 6
      table.uuid :completed_by_actor_id
      table.timestamp :completed_at, precision: 6
      table.timestamps precision: 6
    end
    add_index :preparation_items, [ :preparation_ticket_id, :source_order_item_id ],
      unique: true,
      name: "index_preparation_items_on_ticket_and_source_item"
    add_index :preparation_items, :source_order_item_id,
      unique: true,
      name: "index_preparation_items_on_source_order_item"
    add_index :preparation_items, [ :preparation_ticket_id, :status, :created_at, :id ],
      name: "index_preparation_items_on_ticket_queue"
    add_foreign_key :preparation_items, :users,
      column: :started_by_actor_id,
      on_delete: :restrict
    add_foreign_key :preparation_items, :order_items,
      column: :source_order_item_id,
      on_delete: :restrict
    add_foreign_key :preparation_items, :users,
      column: :completed_by_actor_id,
      on_delete: :restrict
    add_check_constraint :preparation_items,
      "char_length(btrim(product_name_snapshot)) BETWEEN 1 AND 200",
      name: "preparation_items_product_name_present"
    add_check_constraint :preparation_items,
      "char_length(btrim(variant_name_snapshot)) BETWEEN 1 AND 150",
      name: "preparation_items_variant_name_present"
    add_check_constraint :preparation_items,
      "jsonb_typeof(modifier_snapshot) = 'array'",
      name: "preparation_items_modifier_snapshot_array"
    add_check_constraint :preparation_items,
      "source_quote_evidence_fingerprint ~ '^[0-9a-f]{64}$'",
      name: "preparation_items_source_quote_fingerprint_format"
    add_check_constraint :preparation_items,
      "quantity BETWEEN 1 AND 99",
      name: "preparation_items_quantity_valid"
    add_check_constraint :preparation_items,
      "note IS NULL OR char_length(note) BETWEEN 1 AND 500",
      name: "preparation_items_note_length"
    add_check_constraint :preparation_items,
      "status IN ('queued', 'in_progress', 'completed')",
      name: "preparation_items_status_allowed"
    add_check_constraint :preparation_items,
      <<~SQL.squish,
        (status = 'queued' AND started_by_actor_id IS NULL AND started_at IS NULL
          AND completed_by_actor_id IS NULL AND completed_at IS NULL)
        OR (status = 'in_progress' AND started_by_actor_id IS NOT NULL AND started_at IS NOT NULL
          AND completed_by_actor_id IS NULL AND completed_at IS NULL)
        OR (status = 'completed' AND started_by_actor_id IS NOT NULL AND started_at IS NOT NULL
          AND completed_by_actor_id IS NOT NULL AND completed_at IS NOT NULL)
      SQL
      name: "preparation_items_lifecycle_shape"

    execute <<~SQL
      ALTER TABLE public.preparation_tickets
        ADD CONSTRAINT fk_preparation_tickets_order_branch
        FOREIGN KEY (order_id, branch_id)
        REFERENCES public.orders(id, branch_id)
        ON DELETE RESTRICT;

      ALTER TABLE public.preparation_items
        ADD CONSTRAINT fk_preparation_items_ticket_order
        FOREIGN KEY (preparation_ticket_id, order_id)
        REFERENCES public.preparation_tickets(id, order_id)
        ON DELETE RESTRICT;

      CREATE FUNCTION public.validate_preparation_ticket_organization()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF NOT EXISTS (
          SELECT 1
            FROM public.preparation_dispatches
            JOIN public.branches
              ON branches.id = preparation_dispatches.branch_id
            JOIN public.brands ON brands.id = branches.brand_id
           WHERE preparation_dispatches.id = NEW.preparation_dispatch_id
             AND preparation_dispatches.order_id = NEW.order_id
             AND preparation_dispatches.branch_id = NEW.branch_id
             AND brands.organization_id = NEW.organization_id
        ) THEN
          RAISE EXCEPTION 'preparation_ticket_organization_scope_mismatch'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_ticket_organization_scope';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER preparation_tickets_validate_organization
      BEFORE INSERT OR UPDATE OF preparation_dispatch_id, order_id, organization_id, branch_id
      ON public.preparation_tickets
      FOR EACH ROW EXECUTE FUNCTION public.validate_preparation_ticket_organization();

      CREATE FUNCTION public.validate_preparation_item_source_evidence()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF NOT EXISTS (
          SELECT 1
            FROM public.order_items
           WHERE order_items.id = NEW.source_order_item_id
             AND order_items.order_id = NEW.order_id
             AND order_items.product_id = NEW.product_id
             AND order_items.product_name_snapshot = NEW.product_name_snapshot
             AND order_items.variant_id = NEW.variant_id
             AND order_items.variant_name_snapshot = NEW.variant_name_snapshot
             AND order_items.modifier_snapshot = NEW.modifier_snapshot
             AND order_items.confirmed_at IS NOT NULL
             AND order_items.confirmed_at IS NOT DISTINCT FROM NEW.source_confirmed_at
             AND order_items.price_version_id = NEW.source_price_version_id
             AND order_items.publication_decision_reference = NEW.source_publication_decision_reference
             AND order_items.quote_evidence_fingerprint = NEW.source_quote_evidence_fingerprint
             AND order_items.quantity = NEW.quantity
             AND order_items.note IS NOT DISTINCT FROM NEW.note
        ) THEN
          RAISE EXCEPTION 'preparation_item_source_evidence_mismatch'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_item_source_evidence_exact';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER preparation_items_validate_source_evidence
      BEFORE INSERT OR UPDATE OF preparation_ticket_id, order_id, source_order_item_id,
        product_id, product_name_snapshot, variant_id, variant_name_snapshot, modifier_snapshot,
        source_confirmed_at, source_price_version_id, source_publication_decision_reference,
        source_quote_evidence_fingerprint, quantity, note
      ON public.preparation_items
      FOR EACH ROW EXECUTE FUNCTION public.validate_preparation_item_source_evidence();

      CREATE FUNCTION public.protect_preparation_ticket_source_evidence()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION 'preparation_ticket_evidence_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_ticket_evidence_immutable';
        END IF;
        IF NEW.preparation_dispatch_id IS DISTINCT FROM OLD.preparation_dispatch_id
           OR NEW.order_id IS DISTINCT FROM OLD.order_id
           OR NEW.organization_id IS DISTINCT FROM OLD.organization_id
           OR NEW.branch_id IS DISTINCT FROM OLD.branch_id
           OR NEW.order_number_snapshot IS DISTINCT FROM OLD.order_number_snapshot
           OR NEW.source_snapshot_fingerprint IS DISTINCT FROM OLD.source_snapshot_fingerprint
           OR NEW.accepted_at IS DISTINCT FROM OLD.accepted_at
           OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
          RAISE EXCEPTION 'preparation_ticket_source_evidence_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_ticket_source_evidence_immutable';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER preparation_tickets_protect_source_evidence
      BEFORE UPDATE OR DELETE ON public.preparation_tickets
      FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_ticket_source_evidence();

      CREATE FUNCTION public.protect_preparation_item_source_evidence()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION 'preparation_item_evidence_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_item_evidence_immutable';
        END IF;
        IF NEW.preparation_ticket_id IS DISTINCT FROM OLD.preparation_ticket_id
           OR NEW.order_id IS DISTINCT FROM OLD.order_id
           OR NEW.source_order_item_id IS DISTINCT FROM OLD.source_order_item_id
           OR NEW.product_id IS DISTINCT FROM OLD.product_id
           OR NEW.product_name_snapshot IS DISTINCT FROM OLD.product_name_snapshot
           OR NEW.variant_id IS DISTINCT FROM OLD.variant_id
           OR NEW.variant_name_snapshot IS DISTINCT FROM OLD.variant_name_snapshot
           OR NEW.modifier_snapshot IS DISTINCT FROM OLD.modifier_snapshot
           OR NEW.source_confirmed_at IS DISTINCT FROM OLD.source_confirmed_at
           OR NEW.source_price_version_id IS DISTINCT FROM OLD.source_price_version_id
           OR NEW.source_publication_decision_reference IS DISTINCT FROM OLD.source_publication_decision_reference
           OR NEW.source_quote_evidence_fingerprint IS DISTINCT FROM OLD.source_quote_evidence_fingerprint
           OR NEW.quantity IS DISTINCT FROM OLD.quantity
           OR NEW.note IS DISTINCT FROM OLD.note
           OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
          RAISE EXCEPTION 'preparation_item_source_evidence_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_item_source_evidence_immutable';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER preparation_items_protect_source_evidence
      BEFORE UPDATE OR DELETE ON public.preparation_items
      FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_item_source_evidence();
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Preparation Ticket and Item records are retained operational evidence"
  end
end
