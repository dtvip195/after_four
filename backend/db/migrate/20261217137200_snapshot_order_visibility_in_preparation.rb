class SnapshotOrderVisibilityInPreparation < ActiveRecord::Migration[8.1]
  INDEX_NAME = "index_preparation_tickets_on_visibility_window"

  def up
    execute "LOCK TABLE public.preparation_tickets IN ACCESS EXCLUSIVE MODE"
    add_column :preparation_tickets, :order_created_at, :timestamptz
    execute <<~SQL
      ALTER TABLE public.preparation_tickets
        DISABLE TRIGGER preparation_tickets_runtime_transition_guard;
    SQL
    execute <<~SQL
      UPDATE public.preparation_tickets AS tickets
         SET order_created_at = orders.created_at
        FROM public.orders AS orders
       WHERE orders.id = tickets.order_id
         AND orders.branch_id = tickets.branch_id
         AND tickets.order_created_at IS NULL;
    SQL
    execute <<~SQL
      ALTER TABLE public.preparation_tickets
        ENABLE TRIGGER preparation_tickets_runtime_transition_guard;
    SQL
    missing = select_value(<<~SQL).to_i
      SELECT COUNT(*)
        FROM public.preparation_tickets
       WHERE order_created_at IS NULL;
    SQL
    raise ActiveRecord::MigrationError, "Preparation visibility backfill is incomplete" if missing.positive?

    change_column_null :preparation_tickets, :order_created_at, false
    add_index :preparation_tickets,
      [ :branch_id, :order_created_at, :created_at, :id ],
      name: INDEX_NAME

    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.protect_preparation_ticket_source_evidence()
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
           OR NEW.brand_id IS DISTINCT FROM OLD.brand_id
           OR NEW.branch_id IS DISTINCT FROM OLD.branch_id
           OR NEW.order_number_snapshot IS DISTINCT FROM OLD.order_number_snapshot
           OR NEW.source_snapshot_fingerprint IS DISTINCT FROM OLD.source_snapshot_fingerprint
           OR NEW.order_created_at IS DISTINCT FROM OLD.order_created_at
           OR NEW.accepted_at IS DISTINCT FROM OLD.accepted_at
           OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
          RAISE EXCEPTION 'preparation_ticket_source_evidence_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_ticket_source_evidence_immutable';
        END IF;
        RETURN NEW;
      END;
      $function$;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Preparation visibility snapshots are immutable authorization evidence"
  end
end
