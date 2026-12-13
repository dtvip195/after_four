class FixCancelledOrderGuard < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.guard_cancelled_order_mutation()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      DECLARE v_order_id uuid;
      BEGIN
        IF TG_TABLE_NAME = 'orders' THEN
          v_order_id := OLD.id;
        ELSIF TG_OP = 'INSERT' THEN
          v_order_id := NEW.order_id;
        ELSE
          v_order_id := COALESCE(NEW.order_id, OLD.order_id);
        END IF;
        IF EXISTS (
          SELECT 1 FROM public.order_cancellation_cases
           WHERE order_id = v_order_id AND status IN ('executed', 'closed')
        ) THEN
          RAISE EXCEPTION 'Operationally cancelled Order is immutable' USING ERRCODE = '42501';
        END IF;
        RETURN COALESCE(NEW, OLD);
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.guard_cancelled_order_mutation() FROM PUBLIC;

      CREATE OR REPLACE FUNCTION public.enforce_order_item_contract()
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

        IF schema_version = 2 AND item_count = 0 AND order_total <> 0 THEN
          RAISE EXCEPTION 'order_item_contract requires an empty POS 2D Order to have a zero total'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;

        IF order_status = 'draft' AND confirmed_count > 0 THEN
          RAISE EXCEPTION 'order_item_contract forbids sold evidence on a Draft Order'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;

        IF order_status NOT IN ('draft', 'cancelled') AND unconfirmed_count > 0 THEN
          RAISE EXCEPTION 'order_item_contract requires sold evidence after Draft'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;

        IF order_status = 'cancelled' AND unconfirmed_count > 0 AND (
          confirmed_count > 0 OR NOT EXISTS (
            SELECT 1
              FROM public.order_cancellation_cases
             WHERE order_id = contract_order_id
               AND status IN ('executed', 'closed')
          )
        ) THEN
          RAISE EXCEPTION 'order_item_contract requires one executed cancellation case for unsold evidence'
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
      REVOKE ALL ON FUNCTION public.enforce_order_item_contract() FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "The corrected cancellation fence must remain active"
  end
end
