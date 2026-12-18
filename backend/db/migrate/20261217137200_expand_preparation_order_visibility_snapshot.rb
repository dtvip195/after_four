class ExpandPreparationOrderVisibilitySnapshot < ActiveRecord::Migration[8.1]
  INDEX_NAME = "index_preparation_tickets_on_visibility_window"
  PRESENT_CONSTRAINT = "preparation_tickets_order_created_at_present"

  disable_ddl_transaction!

  def up
    execute "SET lock_timeout = '2s'"
    execute "SET statement_timeout = '5min'"

    add_column :preparation_tickets, :order_created_at, :timestamptz unless
      column_exists?(:preparation_tickets, :order_created_at)
    install_expand_evidence_guard
    add_check_constraint(
      :preparation_tickets,
      "order_created_at IS NOT NULL",
      name: PRESENT_CONSTRAINT,
      validate: false
    ) unless check_constraint_exists?(:preparation_tickets, name: PRESENT_CONSTRAINT)
    install_visibility_index
  ensure
    execute "SET lock_timeout = DEFAULT"
    execute "SET statement_timeout = DEFAULT"
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Preparation visibility snapshots are immutable authorization evidence"
  end

  private

  def install_expand_evidence_guard
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.protect_preparation_ticket_source_evidence()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        canonical_order_created_at timestamptz;
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION 'preparation_ticket_evidence_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_ticket_evidence_immutable';
        END IF;

        SELECT orders.created_at
          INTO canonical_order_created_at
          FROM public.orders AS orders
         WHERE orders.id = NEW.order_id
           AND orders.branch_id = NEW.branch_id;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'preparation_ticket_order_source_missing'
            USING ERRCODE = '23514',
              CONSTRAINT = 'preparation_ticket_order_created_at_source';
        END IF;
        IF NEW.order_created_at IS NULL THEN
          NEW.order_created_at := canonical_order_created_at;
        ELSIF NEW.order_created_at IS DISTINCT FROM canonical_order_created_at THEN
          RAISE EXCEPTION 'preparation_ticket_order_created_at_source_mismatch'
            USING ERRCODE = '23514',
              CONSTRAINT = 'preparation_ticket_order_created_at_source';
        END IF;
        IF TG_OP = 'INSERT' THEN
          RETURN NEW;
        END IF;

        IF NEW.preparation_dispatch_id IS DISTINCT FROM OLD.preparation_dispatch_id
           OR NEW.order_id IS DISTINCT FROM OLD.order_id
           OR NEW.brand_id IS DISTINCT FROM OLD.brand_id
           OR NEW.branch_id IS DISTINCT FROM OLD.branch_id
           OR NEW.order_number_snapshot IS DISTINCT FROM OLD.order_number_snapshot
           OR NEW.source_snapshot_fingerprint IS DISTINCT FROM OLD.source_snapshot_fingerprint
           OR (
             NEW.order_created_at IS DISTINCT FROM OLD.order_created_at
             AND NOT (
               OLD.order_created_at IS NULL
               AND EXISTS (
                 SELECT 1
                   FROM public.orders AS orders
                  WHERE orders.id = OLD.order_id
                    AND orders.branch_id = OLD.branch_id
                    AND orders.created_at = NEW.order_created_at
               )
             )
           )
           OR NEW.accepted_at IS DISTINCT FROM OLD.accepted_at
           OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
          RAISE EXCEPTION 'preparation_ticket_source_evidence_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_ticket_source_evidence_immutable';
        END IF;
        RETURN NEW;
      END;
      $function$;

      DROP TRIGGER IF EXISTS preparation_tickets_protect_source_evidence
        ON public.preparation_tickets;
      CREATE TRIGGER preparation_tickets_protect_source_evidence
      BEFORE INSERT OR UPDATE OR DELETE ON public.preparation_tickets
      FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_ticket_source_evidence();
    SQL
  end

  def install_visibility_index
    if select_value("SELECT to_regclass('public.#{INDEX_NAME}')")
      valid = select_value(<<~SQL)
        SELECT indexes.indisvalid
          FROM pg_index AS indexes
         WHERE indexes.indexrelid = 'public.#{INDEX_NAME}'::regclass
      SQL
      return if ActiveModel::Type::Boolean.new.cast(valid)

      execute "DROP INDEX CONCURRENTLY public.#{INDEX_NAME}"
    end

    add_index :preparation_tickets,
      [ :branch_id, :order_created_at, :created_at, :id ],
      name: INDEX_NAME,
      algorithm: :concurrently
  end
end
