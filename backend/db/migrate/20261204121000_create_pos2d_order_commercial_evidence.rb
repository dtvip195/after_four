class CreatePos2dOrderCommercialEvidence < ActiveRecord::Migration[8.1]
  def up
    add_column :orders, :commercial_schema_version, :smallint, null: false, default: 1
    change_column_default :orders, :commercial_schema_version, from: 1, to: 2
    add_column :orders, :confirmation_request_fingerprint, :string, limit: 64
    add_check_constraint :orders,
      "commercial_schema_version IN (1, 2)",
      name: "orders_commercial_schema_version_valid"
    add_check_constraint :orders,
      "confirmation_request_fingerprint IS NULL OR confirmation_request_fingerprint ~ '^[0-9a-f]{64}$'",
      name: "orders_confirmation_request_fingerprint_format"

    create_table :order_items, id: :uuid do |table|
      table.uuid :order_id, null: false
      table.uuid :category_id, null: false
      table.string :category_name_snapshot, null: false, limit: 200
      table.uuid :product_id, null: false
      table.string :product_name_snapshot, null: false, limit: 200
      table.uuid :variant_id, null: false
      table.string :variant_name_snapshot, null: false, limit: 150
      table.jsonb :modifier_snapshot, null: false, default: []
      table.uuid :price_version_id, null: false
      table.uuid :publication_decision_reference, null: false
      table.bigint :unit_price_amount, null: false
      table.integer :quantity, null: false
      table.bigint :line_total_amount, null: false
      table.string :currency_code, null: false, limit: 3
      table.integer :menu_revision, null: false
      table.timestamp :quote_evaluated_at, null: false, precision: 6
      table.timestamp :quote_accepted_at, null: false, precision: 6
      table.string :quote_evidence_fingerprint, null: false, limit: 64
      table.text :note
      table.timestamp :confirmed_at, precision: 6
      table.timestamps precision: 6
    end
    add_index :order_items, [ :order_id, :created_at, :id ], name: "index_order_items_on_order_sequence"
    add_foreign_key :order_items, :orders, on_delete: :restrict
    add_check_constraint :order_items,
      "quantity BETWEEN 1 AND 99",
      name: "order_items_quantity_valid"
    add_check_constraint :order_items,
      "unit_price_amount > 0 AND line_total_amount > 0 " \
        "AND line_total_amount::numeric = unit_price_amount::numeric * quantity::numeric",
      name: "order_items_amounts_exact"
    add_check_constraint :order_items,
      "currency_code = 'VND'",
      name: "order_items_currency_vnd"
    add_check_constraint :order_items,
      "menu_revision >= 0",
      name: "order_items_menu_revision_nonnegative"
    add_check_constraint :order_items,
      "jsonb_typeof(modifier_snapshot) = 'array'",
      name: "order_items_modifier_snapshot_array"
    add_check_constraint :order_items,
      "quote_evidence_fingerprint ~ '^[0-9a-f]{64}$'",
      name: "order_items_quote_fingerprint_format"
    add_check_constraint :order_items,
      "note IS NULL OR char_length(note) BETWEEN 1 AND 500",
      name: "order_items_note_length"

    create_table :order_operation_receipts, id: :uuid do |table|
      table.uuid :branch_id, null: false
      table.uuid :order_id, null: false
      table.string :operation_type, null: false, limit: 40
      table.string :idempotency_key, null: false, limit: 200
      table.string :request_fingerprint, null: false, limit: 64
      table.integer :result_order_version, null: false
      table.uuid :result_item_id
      table.uuid :actor_id, null: false
      table.timestamp :occurred_at, null: false, precision: 6
      table.timestamps precision: 6
    end
    add_index :order_operation_receipts,
      [ :order_id, :operation_type, :idempotency_key ],
      unique: true,
      name: "index_order_operation_receipts_on_semantic_key"
    add_check_constraint :order_operation_receipts,
      "operation_type IN ('item_add', 'item_update', 'item_remove', 'draft_reprice')",
      name: "order_operation_receipts_type_valid"
    add_check_constraint :order_operation_receipts,
      "request_fingerprint ~ '^[0-9a-f]{64}$'",
      name: "order_operation_receipts_fingerprint_format"
    add_check_constraint :order_operation_receipts,
      "result_order_version >= 0",
      name: "order_operation_receipts_version_nonnegative"
    execute <<~SQL
      ALTER TABLE public.order_operation_receipts
        ADD CONSTRAINT fk_order_operation_receipts_order_branch
        FOREIGN KEY (order_id, branch_id)
        REFERENCES public.orders(id, branch_id)
        ON DELETE RESTRICT;

      CREATE FUNCTION public.protect_confirmed_order_item_evidence()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF OLD.confirmed_at IS NOT NULL THEN
          RAISE EXCEPTION 'order_item_sold_evidence_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_sold_evidence_immutable';
        END IF;
        IF TG_OP = 'DELETE' THEN
          RETURN OLD;
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER order_items_protect_sold_evidence
      BEFORE UPDATE OR DELETE ON public.order_items
      FOR EACH ROW EXECUTE FUNCTION public.protect_confirmed_order_item_evidence();

      CREATE FUNCTION public.enforce_order_item_contract()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        contract_order_id uuid;
        order_status varchar;
        order_total bigint;
        order_currency varchar;
        schema_version smallint;
        item_count integer;
        unconfirmed_count integer;
        confirmed_count integer;
        item_total numeric;
        currency_count integer;
        item_currency varchar;
      BEGIN
        IF TG_TABLE_NAME = 'orders' THEN
          contract_order_id := NEW.id;
        ELSIF TG_OP = 'DELETE' THEN
          contract_order_id := OLD.order_id;
        ELSE
          contract_order_id := NEW.order_id;
        END IF;

        SELECT status, total_amount, currency_code, commercial_schema_version
          INTO order_status, order_total, order_currency, schema_version
          FROM public.orders
         WHERE id = contract_order_id
         FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'order_item_contract requires an existing Order'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;

        SELECT COUNT(*),
               COUNT(*) FILTER (WHERE confirmed_at IS NULL),
               COUNT(*) FILTER (WHERE confirmed_at IS NOT NULL),
               COALESCE(SUM(line_total_amount::numeric), 0),
               COUNT(DISTINCT currency_code),
               MIN(currency_code)
          INTO item_count, unconfirmed_count, confirmed_count, item_total,
               currency_count, item_currency
          FROM public.order_items
         WHERE order_id = contract_order_id;

        IF item_count > 0
           AND (item_total <> order_total::numeric
             OR currency_count <> 1
             OR item_currency IS DISTINCT FROM order_currency) THEN
          RAISE EXCEPTION 'order_item_contract requires exact server-derived Order total and currency'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;

        IF order_status = 'draft' AND confirmed_count > 0 THEN
          RAISE EXCEPTION 'order_item_contract forbids sold evidence on a Draft Order'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;

        IF order_status <> 'draft' AND unconfirmed_count > 0 THEN
          RAISE EXCEPTION 'order_item_contract requires sold evidence after Draft'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;

        IF schema_version = 2
           AND order_status IN ('confirmed', 'held', 'expired')
           AND item_count = 0 THEN
          RAISE EXCEPTION 'order_item_contract requires a nonempty POS 2D Order'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;

        IF TG_OP = 'DELETE' THEN
          RETURN OLD;
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE CONSTRAINT TRIGGER order_items_enforce_order_contract
      AFTER INSERT OR UPDATE OR DELETE ON public.order_items
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.enforce_order_item_contract();

      CREATE CONSTRAINT TRIGGER orders_enforce_item_contract
      AFTER INSERT OR UPDATE ON public.orders
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.enforce_order_item_contract();

      CREATE FUNCTION public.protect_order_operation_receipt()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'order_operation_receipt_immutable'
          USING ERRCODE = '23514', CONSTRAINT = 'order_operation_receipt_immutable';
      END;
      $function$;

      CREATE TRIGGER order_operation_receipts_reject_mutation
      BEFORE UPDATE OR DELETE ON public.order_operation_receipts
      FOR EACH ROW EXECUTE FUNCTION public.protect_order_operation_receipt();
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "POS 2D commercial evidence and command receipts are retained business records"
  end
end
