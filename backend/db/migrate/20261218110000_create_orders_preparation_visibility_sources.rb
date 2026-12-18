class CreateOrdersPreparationVisibilitySources < ActiveRecord::Migration[8.1]
  SOURCE_TABLE = "orders_preparation_visibility_sources"
  CHECKPOINT_TABLE = "orders_preparation_visibility_backfill_runs"
  TRIGGER_FUNCTION = "public.orders_publish_preparation_visibility_source()"
  TRIGGER_NAME = "orders_publish_preparation_visibility_source"

  disable_ddl_transaction!

  def up
    execute "SET lock_timeout = '2s'"
    execute "SET statement_timeout = '30s'"

    create_source_table
    create_checkpoint_table
    install_source_writer
    revoke_function_execution
  ensure
    execute "SET lock_timeout = DEFAULT"
    execute "SET statement_timeout = DEFAULT"
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Order visibility source evidence is required for forward recovery"
  end

  private

  def create_source_table
    unless table_exists?(SOURCE_TABLE)
      create_table SOURCE_TABLE, id: false do |table|
        table.uuid :order_id, null: false
        table.uuid :brand_id, null: false
        table.uuid :branch_id, null: false
        table.datetime :order_created_at, null: false, precision: 6
        table.string :source_snapshot_fingerprint, null: false, limit: 64
        table.datetime :created_at, null: false, precision: 6
        table.datetime :updated_at, null: false, precision: 6
      end
    end
    unless primary_key_exists?(SOURCE_TABLE)
      execute <<~SQL
        ALTER TABLE public.#{SOURCE_TABLE}
          ADD CONSTRAINT #{SOURCE_TABLE}_pkey PRIMARY KEY (order_id)
      SQL
    end
    add_foreign_key SOURCE_TABLE, :orders, column: :order_id, on_delete: :restrict unless
      foreign_key_exists?(SOURCE_TABLE, column: :order_id, to_table: :orders)
    add_foreign_key SOURCE_TABLE, :brands, column: :brand_id, on_delete: :restrict unless
      foreign_key_exists?(SOURCE_TABLE, column: :brand_id, to_table: :brands)
    add_foreign_key SOURCE_TABLE, :branches, column: :branch_id, on_delete: :restrict unless
      foreign_key_exists?(SOURCE_TABLE, column: :branch_id, to_table: :branches)
    add_check_constraint SOURCE_TABLE,
      "source_snapshot_fingerprint ~ '^[0-9a-f]{64}$'",
      name: "orders_preparation_visibility_source_fingerprint_format" unless
      check_constraint_exists?(SOURCE_TABLE, name: "orders_preparation_visibility_source_fingerprint_format")
    add_index SOURCE_TABLE, [ :brand_id, :branch_id, :order_created_at, :order_id ],
      name: "index_orders_preparation_visibility_sources_on_scope" unless
      index_exists?(SOURCE_TABLE, name: "index_orders_preparation_visibility_sources_on_scope")
  end

  def create_checkpoint_table
    unless table_exists?(CHECKPOINT_TABLE)
      create_table CHECKPOINT_TABLE, id: false do |table|
        table.integer :id, null: false
        table.uuid :last_order_id
        table.bigint :processed_count, null: false, default: 0
        table.string :status, null: false, default: "pending", limit: 20
        table.text :last_error
        table.datetime :started_at, precision: 6
        table.datetime :completed_at, precision: 6
        table.datetime :updated_at, null: false, precision: 6
      end
    end
    unless primary_key_exists?(CHECKPOINT_TABLE)
      execute <<~SQL
        ALTER TABLE public.#{CHECKPOINT_TABLE}
          ADD CONSTRAINT #{CHECKPOINT_TABLE}_pkey PRIMARY KEY (id)
      SQL
    end
    add_check_constraint CHECKPOINT_TABLE,
      "status IN ('pending', 'running', 'blocked', 'complete')",
      name: "orders_preparation_visibility_backfill_status" unless
      check_constraint_exists?(CHECKPOINT_TABLE, name: "orders_preparation_visibility_backfill_status")
    execute <<~SQL
      INSERT INTO public.#{CHECKPOINT_TABLE} (id, updated_at)
      VALUES (1, clock_timestamp())
      ON CONFLICT (id) DO NOTHING
    SQL
  end

  def primary_key_exists?(table)
    select_value(<<~SQL).present?
      SELECT 1
        FROM pg_constraint
       WHERE conrelid = 'public.#{table}'::regclass
         AND contype = 'p'
    SQL
  end

  def install_source_writer
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.orders_publish_preparation_visibility_source()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, public
      AS $function$
      DECLARE
        v_brand_id uuid;
        v_now timestamptz := clock_timestamp();
      BEGIN
        SELECT branches.brand_id
          INTO v_brand_id
          FROM public.branches AS branches
         WHERE branches.id = NEW.branch_id;
        IF v_brand_id IS NULL THEN
          RAISE EXCEPTION 'order_visibility_source_branch_missing'
            USING ERRCODE = '23514',
              CONSTRAINT = 'orders_preparation_visibility_source_scope';
        END IF;

        INSERT INTO public.orders_preparation_visibility_sources (
          order_id, brand_id, branch_id, order_created_at,
          source_snapshot_fingerprint, created_at, updated_at
        ) VALUES (
          NEW.id, v_brand_id, NEW.branch_id, NEW.created_at,
          encode(
            public.digest(
              convert_to(NEW.id::text || ':' || NEW.branch_id::text || ':' || NEW.created_at::text, 'UTF8'),
              'sha256'
            ), 'hex'
          ),
          v_now, v_now
        )
        ON CONFLICT (order_id) DO UPDATE SET
          brand_id = EXCLUDED.brand_id,
          branch_id = EXCLUDED.branch_id,
          order_created_at = EXCLUDED.order_created_at,
          source_snapshot_fingerprint = EXCLUDED.source_snapshot_fingerprint,
          updated_at = EXCLUDED.updated_at;
        RETURN NEW;
      END;
      $function$;

      DROP TRIGGER IF EXISTS #{TRIGGER_NAME} ON public.orders;
      CREATE TRIGGER #{TRIGGER_NAME}
      AFTER INSERT OR UPDATE OF branch_id, created_at ON public.orders
      FOR EACH ROW EXECUTE FUNCTION #{TRIGGER_FUNCTION};
    SQL
  end

  def revoke_function_execution
    execute <<~SQL
      REVOKE ALL ON FUNCTION #{TRIGGER_FUNCTION} FROM PUBLIC;
    SQL
  end
end
