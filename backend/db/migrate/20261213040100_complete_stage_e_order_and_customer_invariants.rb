class CompleteStageEOrderAndCustomerInvariants < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '60s'"

    unless column_exists?(:customer_profiles, :creation_idempotency_key)
      add_column :customer_profiles, :creation_idempotency_key, :string, limit: 200
      execute <<~SQL
        UPDATE public.customer_profiles
           SET creation_idempotency_key = 'retained-' || id::text
         WHERE creation_idempotency_key IS NULL
      SQL
      change_column_null :customer_profiles, :creation_idempotency_key, false
      add_index :customer_profiles, [ :organization_id, :creation_idempotency_key ], unique: true,
        name: "uq_customer_profiles_creation_request"
    end

    replace_order_item_contract!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Stage E Customer idempotency and authoritative Order total semantics must remain active"
  end

  private

  def replace_order_item_contract!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.enforce_order_item_contract()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        contract_order_id uuid;
        order_status varchar;
        order_total bigint;
        order_gross_total bigint;
        order_redemption bigint;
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

        SELECT status, total_amount, gross_total_amount, loyalty_redemption_amount,
               currency_code, commercial_schema_version
          INTO order_status, order_total, order_gross_total, order_redemption,
               order_currency, schema_version
          FROM public.orders WHERE id = contract_order_id FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'order_item_contract requires an existing Order'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;

        SELECT COUNT(*), COUNT(*) FILTER (WHERE confirmed_at IS NULL),
               COUNT(*) FILTER (WHERE confirmed_at IS NOT NULL),
               COALESCE(SUM(line_total_amount::numeric), 0),
               COUNT(DISTINCT currency_code), MIN(currency_code)
          INTO item_count, unconfirmed_count, confirmed_count, item_total,
               currency_count, item_currency
          FROM public.order_items WHERE order_id = contract_order_id;

        IF item_count > 0 AND (
          item_total <> order_gross_total::numeric OR
          order_total <> order_gross_total - order_redemption OR
          currency_count <> 1 OR item_currency IS DISTINCT FROM order_currency
        ) THEN
          RAISE EXCEPTION 'order_item_contract requires exact gross, redemption and net totals'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;
        IF schema_version = 2 AND item_count = 0 AND (
          order_total <> 0 OR order_gross_total <> 0 OR order_redemption <> 0
        ) THEN
          RAISE EXCEPTION 'order_item_contract requires an empty POS 2D Order to have zero totals'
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
            SELECT 1 FROM public.order_cancellation_cases
             WHERE order_id = contract_order_id AND status IN ('executed', 'closed')
          )
        ) THEN
          RAISE EXCEPTION 'order_item_contract requires one executed cancellation case for unsold evidence'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;
        IF schema_version = 2 AND order_status IN ('confirmed', 'held', 'expired')
           AND item_count = 0 THEN
          RAISE EXCEPTION 'order_item_contract requires a nonempty POS 2D Order'
            USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
        END IF;
        RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.enforce_order_item_contract() FROM PUBLIC;
    SQL
  end
end
