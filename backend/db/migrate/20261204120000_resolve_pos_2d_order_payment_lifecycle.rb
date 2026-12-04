class ResolvePos2dOrderPaymentLifecycle < ActiveRecord::Migration[8.1]
  FUNCTION_NAME = "enforce_order_payment_contract"
  REQUIRED_PAYMENT_STATUSES = %w[confirmed held expired].freeze

  def up
    execute "LOCK TABLE public.orders, public.payments IN ACCESS EXCLUSIVE MODE"
    verify_existing_contract!

    execute <<~SQL
      DROP TRIGGER IF EXISTS orders_protect_payment_contract ON public.orders;
      DROP TRIGGER IF EXISTS payments_enforce_order_contract ON public.payments;
      DROP FUNCTION IF EXISTS public.#{FUNCTION_NAME}();

      ALTER TABLE public.orders DROP CONSTRAINT orders_total_positive;
      ALTER TABLE public.orders
        ADD CONSTRAINT orders_total_valid_for_lifecycle
        CHECK (
          (status = 'draft' AND total_amount >= 0)
          OR (status <> 'draft' AND total_amount > 0)
        );

      CREATE FUNCTION public.#{FUNCTION_NAME}()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        order_total bigint;
        order_currency varchar;
        order_status varchar;
        payment_target bigint;
        payment_currency varchar;
        payment_count integer;
        contract_order_id uuid;
      BEGIN
        IF TG_TABLE_NAME = 'orders' THEN
          IF TG_OP = 'UPDATE'
             AND (NEW.total_amount IS DISTINCT FROM OLD.total_amount
               OR NEW.currency_code IS DISTINCT FROM OLD.currency_code)
             AND (OLD.status <> 'draft' OR NEW.status <> 'draft') THEN
            RAISE EXCEPTION 'payment_order_contract freezes Order amount and currency after Draft'
              USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
          END IF;
          contract_order_id := NEW.id;
        ELSIF TG_OP = 'DELETE' THEN
          contract_order_id := OLD.order_id;
        ELSIF TG_OP = 'UPDATE' AND NEW.order_id IS DISTINCT FROM OLD.order_id THEN
          RAISE EXCEPTION 'payment_order_contract forbids changing Payment commercial identity'
            USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
        ELSE
          contract_order_id := NEW.order_id;
        END IF;

        SELECT orders.total_amount, orders.currency_code, orders.status
          INTO order_total, order_currency, order_status
          FROM public.orders
         WHERE orders.id = contract_order_id
         FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'payment_order_contract requires an existing Order'
            USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
        END IF;

        SELECT COUNT(*), MIN(payments.target_amount), MIN(payments.currency_code)
          INTO payment_count, payment_target, payment_currency
          FROM public.payments
         WHERE payments.order_id = contract_order_id;

        IF order_status IN ('confirmed', 'held', 'expired') AND payment_count <> 1 THEN
          RAISE EXCEPTION 'payment_order_contract requires exactly one Payment after Draft'
            USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
        END IF;

        IF payment_count = 1
           AND (payment_target IS DISTINCT FROM order_total
             OR payment_currency IS DISTINCT FROM order_currency) THEN
          RAISE EXCEPTION 'payment_order_contract requires exact Order amount and currency'
            USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
        END IF;

        IF TG_OP = 'DELETE' THEN
          RETURN OLD;
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE CONSTRAINT TRIGGER payments_enforce_order_contract
      AFTER INSERT OR UPDATE OR DELETE ON public.payments
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.#{FUNCTION_NAME}();

      CREATE CONSTRAINT TRIGGER orders_protect_payment_contract
      AFTER INSERT OR UPDATE ON public.orders
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.#{FUNCTION_NAME}();
    SQL
  end

  def down
    execute "LOCK TABLE public.orders, public.payments IN ACCESS EXCLUSIVE MODE"
    zero_drafts = select_value("SELECT COUNT(*) FROM public.orders WHERE total_amount <= 0").to_i
    if zero_drafts.positive?
      raise ActiveRecord::IrreversibleMigration,
        "cannot restore the pre-POS-2D contract while #{zero_drafts} zero-total Draft Orders exist"
    end

    execute <<~SQL
      DROP TRIGGER IF EXISTS orders_protect_payment_contract ON public.orders;
      DROP TRIGGER IF EXISTS payments_enforce_order_contract ON public.payments;
      DROP FUNCTION IF EXISTS public.#{FUNCTION_NAME}();

      ALTER TABLE public.orders DROP CONSTRAINT orders_total_valid_for_lifecycle;
      ALTER TABLE public.orders
        ADD CONSTRAINT orders_total_positive CHECK (total_amount > 0);
    SQL

    execute legacy_contract_sql
  end

  private

  def verify_existing_contract!
    mismatch_count = select_value(<<~SQL).to_i
      SELECT COUNT(*)
      FROM public.payments
      JOIN public.orders ON orders.id = payments.order_id
      WHERE payments.target_amount <> orders.total_amount
         OR payments.currency_code <> orders.currency_code
    SQL
    missing_count = select_value(<<~SQL).to_i
      SELECT COUNT(*)
      FROM public.orders
      LEFT JOIN public.payments ON payments.order_id = orders.id
      WHERE orders.status IN (#{REQUIRED_PAYMENT_STATUSES.map { |status| connection.quote(status) }.join(', ')})
        AND payments.id IS NULL
    SQL
    return if mismatch_count.zero? && missing_count.zero?

    raise ActiveRecord::MigrationError,
      "cannot resolve POS 2D payment_order_contract: #{mismatch_count} mismatched and " \
        "#{missing_count} missing required Payment rows; no historical data was changed"
  end

  def legacy_contract_sql
    <<~SQL
      CREATE FUNCTION public.#{FUNCTION_NAME}()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        order_total bigint;
        order_currency varchar;
        payment_target bigint;
        payment_currency varchar;
        contract_order_id uuid;
      BEGIN
        IF TG_TABLE_NAME = 'orders' THEN
          IF (NEW.total_amount IS DISTINCT FROM OLD.total_amount
              OR NEW.currency_code IS DISTINCT FROM OLD.currency_code)
             AND (OLD.status <> 'draft' OR NEW.status <> 'draft') THEN
            RAISE EXCEPTION 'payment_order_contract freezes Order amount and currency after Draft'
              USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
          END IF;
          contract_order_id := NEW.id;
        ELSIF TG_OP = 'UPDATE' AND NEW.order_id IS DISTINCT FROM OLD.order_id THEN
          RAISE EXCEPTION 'payment_order_contract forbids changing Payment commercial identity'
            USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
        ELSE
          contract_order_id := NEW.order_id;
        END IF;

        SELECT orders.total_amount, orders.currency_code
          INTO order_total, order_currency
          FROM public.orders
         WHERE orders.id = contract_order_id;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'payment_order_contract requires an existing Order'
            USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
        END IF;

        SELECT payments.target_amount, payments.currency_code
          INTO payment_target, payment_currency
          FROM public.payments
         WHERE payments.order_id = contract_order_id;
        IF FOUND
           AND (payment_target IS DISTINCT FROM order_total
             OR payment_currency IS DISTINCT FROM order_currency) THEN
          RAISE EXCEPTION 'payment_order_contract requires exact Order amount and currency'
            USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE CONSTRAINT TRIGGER payments_enforce_order_contract
      AFTER INSERT OR UPDATE ON public.payments
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.#{FUNCTION_NAME}();

      CREATE CONSTRAINT TRIGGER orders_protect_payment_contract
      AFTER UPDATE ON public.orders
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.#{FUNCTION_NAME}();
    SQL
  end
end
