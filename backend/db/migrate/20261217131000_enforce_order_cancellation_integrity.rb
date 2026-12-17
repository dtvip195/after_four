class EnforceOrderCancellationIntegrity < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.enforce_safe_order_cancellation_insert()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF NEW.status <> 'executed'
           OR NEW.order_status_snapshot NOT IN ('draft', 'confirmed', 'held', 'expired')
           OR NEW.payment_state_snapshot <> 'unpaid'
           OR NEW.preparation_state_snapshot <> 'none'
           OR NEW.refund_required_amount <> 0
           OR NEW.executed_by_actor_id IS NULL
           OR NEW.executed_at IS NULL THEN
          RAISE EXCEPTION 'Unsafe Order cancellation evidence is not accepted'
            USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE OR REPLACE FUNCTION public.protect_order_cancellation_evidence()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION 'Order cancellation history is immutable'
            USING ERRCODE = '42501';
        END IF;
        IF ROW(
          NEW.brand_id, NEW.branch_id, NEW.order_id,
          NEW.order_status_snapshot, NEW.payment_state_snapshot,
          NEW.preparation_state_snapshot, NEW.refund_required_amount,
          NEW.currency_code, NEW.reason, NEW.requested_by_actor_id,
          NEW.request_idempotency_key, NEW.requested_at, NEW.created_at
        ) IS DISTINCT FROM ROW(
          OLD.brand_id, OLD.branch_id, OLD.order_id,
          OLD.order_status_snapshot, OLD.payment_state_snapshot,
          OLD.preparation_state_snapshot, OLD.refund_required_amount,
          OLD.currency_code, OLD.reason, OLD.requested_by_actor_id,
          OLD.request_idempotency_key, OLD.requested_at, OLD.created_at
        ) THEN
          RAISE EXCEPTION 'Order cancellation evidence is immutable'
            USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE OR REPLACE FUNCTION public.reject_order_delete()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Order deletion is prohibited' USING ERRCODE = '42501';
      END;
      $function$;

      DROP TRIGGER IF EXISTS order_cancellation_cases_reject_delete
        ON public.order_cancellation_cases;
      DROP TRIGGER IF EXISTS order_cancellation_cases_safe_insert
        ON public.order_cancellation_cases;
      DROP TRIGGER IF EXISTS order_cancellation_cases_protect_evidence
        ON public.order_cancellation_cases;
      DROP TRIGGER IF EXISTS orders_reject_delete ON public.orders;

      CREATE TRIGGER order_cancellation_cases_safe_insert
        BEFORE INSERT ON public.order_cancellation_cases
        FOR EACH ROW EXECUTE FUNCTION public.enforce_safe_order_cancellation_insert();
      CREATE TRIGGER order_cancellation_cases_protect_evidence
        BEFORE UPDATE OR DELETE ON public.order_cancellation_cases
        FOR EACH ROW EXECUTE FUNCTION public.protect_order_cancellation_evidence();
      CREATE TRIGGER orders_reject_delete
        BEFORE DELETE ON public.orders
        FOR EACH ROW EXECUTE FUNCTION public.reject_order_delete();

      REVOKE ALL ON FUNCTION public.enforce_safe_order_cancellation_insert(),
        public.protect_order_cancellation_evidence(), public.reject_order_delete()
        FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Order deletion and cancellation evidence protections must remain in force"
  end
end
