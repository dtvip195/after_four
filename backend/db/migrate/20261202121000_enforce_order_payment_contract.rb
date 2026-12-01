class EnforceOrderPaymentContract < ActiveRecord::Migration[8.1]
  FUNCTION_NAME = "enforce_order_payment_contract"

  def up
    mismatch_count = select_value(<<~SQL).to_i
      SELECT COUNT(*)
      FROM payments
      JOIN orders ON orders.id = payments.order_id
      WHERE payments.target_amount <> orders.total_amount
         OR payments.currency_code <> orders.currency_code
    SQL
    if mismatch_count.positive?
      raise ActiveRecord::MigrationError,
        "cannot enforce payment_order_contract: #{mismatch_count} Payment targets differ from their Orders"
    end

    execute <<~SQL
      CREATE FUNCTION public.#{FUNCTION_NAME}()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        order_total bigint;
        order_currency varchar;
      BEGIN
        IF TG_TABLE_NAME = 'orders' THEN
          IF NEW.total_amount IS DISTINCT FROM OLD.total_amount
             OR NEW.currency_code IS DISTINCT FROM OLD.currency_code THEN
            RAISE EXCEPTION 'payment_order_contract forbids changing Order amount or currency'
              USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
          END IF;
          RETURN NEW;
        END IF;

        IF TG_OP = 'UPDATE'
           AND (NEW.order_id IS DISTINCT FROM OLD.order_id
             OR NEW.target_amount IS DISTINCT FROM OLD.target_amount
             OR NEW.currency_code IS DISTINCT FROM OLD.currency_code) THEN
          RAISE EXCEPTION 'payment_order_contract forbids changing Payment commercial identity'
            USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
        END IF;

        SELECT orders.total_amount, orders.currency_code
          INTO order_total, order_currency
          FROM public.orders
         WHERE orders.id = NEW.order_id;
        IF NOT FOUND
           OR NEW.target_amount IS DISTINCT FROM order_total
           OR NEW.currency_code IS DISTINCT FROM order_currency THEN
          RAISE EXCEPTION 'payment_order_contract requires exact Order amount and currency'
            USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER payments_enforce_order_contract
      BEFORE INSERT OR UPDATE OF order_id, target_amount, currency_code ON public.payments
      FOR EACH ROW EXECUTE FUNCTION public.#{FUNCTION_NAME}();

      CREATE TRIGGER orders_protect_payment_contract
      BEFORE UPDATE OF total_amount, currency_code ON public.orders
      FOR EACH ROW EXECUTE FUNCTION public.#{FUNCTION_NAME}();
    SQL
  end

  def down
    execute <<~SQL
      DROP TRIGGER IF EXISTS orders_protect_payment_contract ON public.orders;
      DROP TRIGGER IF EXISTS payments_enforce_order_contract ON public.payments;
      DROP FUNCTION IF EXISTS public.#{FUNCTION_NAME}();
    SQL
  end
end
