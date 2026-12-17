class SerializePaymentSuccessWithOrderCancellation < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"

    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.guard_cancelled_payment_success()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      DECLARE
        v_order_id uuid;
        v_order_status character varying;
      BEGIN
        IF NEW.status = 'succeeded'
           AND (TG_OP = 'INSERT' OR OLD.status IS DISTINCT FROM NEW.status) THEN
          SELECT payments.order_id
            INTO STRICT v_order_id
            FROM public.payments AS payments
           WHERE payments.id = NEW.payment_id;

          -- A row lock alone is not enough here: a serializable cancellation can wait
          -- for a payment transaction that never writes the Order and then continue
          -- using its older financial snapshot. This no-op write creates an MVCC
          -- conflict, so exactly one successful payment/cancellation transition wins.
          UPDATE public.orders AS orders
             SET updated_at = orders.updated_at
           WHERE orders.id = v_order_id
           RETURNING orders.status INTO STRICT v_order_status;

          IF v_order_status = 'cancelled' OR EXISTS (
            SELECT 1
              FROM public.order_cancellation_cases AS cases
             WHERE cases.order_id = v_order_id
               AND cases.status IN ('executed', 'closed')
          ) THEN
            RAISE EXCEPTION 'Cancelled Order cannot receive a new successful Payment'
              USING ERRCODE = '42501';
          END IF;
        END IF;
        RETURN NEW;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'Successful Payment must resolve one exact Order'
          USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.guard_cancelled_payment_success() FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Payment/cancellation serialization protection cannot be removed safely"
  end
end
