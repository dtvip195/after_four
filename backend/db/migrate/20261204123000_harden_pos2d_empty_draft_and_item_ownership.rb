class HardenPos2dEmptyDraftAndItemOwnership < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      LOCK TABLE public.orders, public.order_items IN ACCESS EXCLUSIVE MODE;

      DO $block$
      BEGIN
        IF EXISTS (
          SELECT 1
            FROM public.orders AS orders
           WHERE orders.commercial_schema_version = 2
             AND orders.total_amount <> 0
             AND NOT EXISTS (
               SELECT 1
                 FROM public.order_items AS items
                WHERE items.order_id = orders.id
             )
        ) THEN
          RAISE EXCEPTION 'POS 2D integrity preflight found an empty Order with a nonzero total';
        END IF;
      END;
      $block$;

      CREATE FUNCTION public.protect_order_item_ownership()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF NEW.order_id IS DISTINCT FROM OLD.order_id THEN
          RAISE EXCEPTION 'order_item_order_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_order_immutable';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER order_items_reject_reparenting
      BEFORE UPDATE OF order_id ON public.order_items
      FOR EACH ROW EXECUTE FUNCTION public.protect_order_item_ownership();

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
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "POS 2D item ownership and empty-Draft integrity hardening is one-way"
  end
end
