class EnablePreparationVisibilityRecovery < ActiveRecord::Migration[8.1]
  SOURCE_TABLE = "public.orders_preparation_visibility_sources"
  INDEX_NAME = "index_preparation_tickets_on_visibility_window"
  PRESENCE_CONSTRAINT = "preparation_tickets_order_created_at_present"
  TRIGGER_FUNCTION = "public.fill_preparation_order_visibility_snapshot()"
  TRIGGER_NAME = "preparation_tickets_fill_order_visibility_snapshot"

  disable_ddl_transaction!

  def up
    execute "SET lock_timeout = '2s'"
    execute "SET statement_timeout = '30s'"

    add_snapshot_column_if_missing
    install_snapshot_writer
    add_presence_constraint_if_missing
    install_visibility_index
    revoke_function_execution
  ensure
    execute "SET lock_timeout = DEFAULT"
    execute "SET statement_timeout = DEFAULT"
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Preparation visibility recovery is a forward-only compatibility boundary"
  end

  private

  def add_snapshot_column_if_missing
    return if column_exists?(:preparation_tickets, :order_created_at)

    add_column :preparation_tickets, :order_created_at, :timestamptz
  end

  def install_snapshot_writer
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.fill_preparation_order_visibility_snapshot()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, public
      AS $function$
      DECLARE
        v_source public.orders_preparation_visibility_sources%ROWTYPE;
      BEGIN
        SELECT sources.*
          INTO v_source
          FROM public.orders_preparation_visibility_sources AS sources
         WHERE sources.order_id = NEW.order_id;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'preparation_order_visibility_source_missing'
            USING ERRCODE = '23514',
              CONSTRAINT = 'preparation_tickets_order_visibility_source';
        END IF;
        IF v_source.branch_id IS DISTINCT FROM NEW.branch_id
           OR v_source.brand_id IS DISTINCT FROM NEW.brand_id THEN
          RAISE EXCEPTION 'preparation_order_visibility_source_scope_mismatch'
            USING ERRCODE = '23514',
              CONSTRAINT = 'preparation_tickets_order_visibility_source';
        END IF;
        IF NEW.order_created_at IS NULL THEN
          NEW.order_created_at := v_source.order_created_at;
        ELSIF NEW.order_created_at IS DISTINCT FROM v_source.order_created_at THEN
          RAISE EXCEPTION 'preparation_order_visibility_source_timestamp_mismatch'
            USING ERRCODE = '23514',
              CONSTRAINT = 'preparation_tickets_order_visibility_source';
        END IF;
        RETURN NEW;
      END;
      $function$;

      DROP TRIGGER IF EXISTS #{TRIGGER_NAME} ON public.preparation_tickets;
      CREATE TRIGGER #{TRIGGER_NAME}
      BEFORE INSERT OR UPDATE OF order_id, brand_id, branch_id, order_created_at
      ON public.preparation_tickets
      FOR EACH ROW EXECUTE FUNCTION #{TRIGGER_FUNCTION};
    SQL
  end

  def add_presence_constraint_if_missing
    return if check_constraint_exists?(:preparation_tickets, name: PRESENCE_CONSTRAINT)

    add_check_constraint :preparation_tickets,
      "order_created_at IS NOT NULL",
      name: PRESENCE_CONSTRAINT,
      validate: false
  end

  def install_visibility_index
    if index_exists?(:preparation_tickets, name: INDEX_NAME)
      valid = select_value(<<~SQL)
        SELECT indisvalid
          FROM pg_index
         WHERE indexrelid = 'public.#{INDEX_NAME}'::regclass
      SQL
      return if ActiveModel::Type::Boolean.new.cast(valid)

      execute "DROP INDEX CONCURRENTLY IF EXISTS public.#{INDEX_NAME}"
    end

    add_index :preparation_tickets,
      [ :branch_id, :order_created_at, :created_at, :id ],
      name: INDEX_NAME,
      algorithm: :concurrently
  end

  def revoke_function_execution
    execute <<~SQL
      REVOKE ALL ON FUNCTION #{TRIGGER_FUNCTION} FROM PUBLIC;
    SQL
  end
end
