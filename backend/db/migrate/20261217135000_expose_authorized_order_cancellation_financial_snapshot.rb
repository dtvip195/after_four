class ExposeAuthorizedOrderCancellationFinancialSnapshot < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    execute <<~SQL
      CREATE FUNCTION public.payment_order_cancellation_financial_snapshot(
        p_session_secret character varying,
        p_actor_id uuid,
        p_brand_id uuid,
        p_branch_id uuid,
        p_session_id uuid,
        p_capability character varying,
        p_authority_kind character varying,
        p_membership_reference uuid,
        p_employee_reference uuid,
        p_assurance_reference uuid,
        p_authorized_at timestamp with time zone,
        p_order_id uuid
      ) RETURNS TABLE(
        financial_state character varying,
        refundable_amount bigint,
        currency_code character varying,
        successful_refund_amount bigint,
        blockers text[]
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      DECLARE
        v_payment public.payments%ROWTYPE;
        v_blockers text[] := ARRAY[]::text[];
        v_successful_refund_amount bigint := 0;
      BEGIN
        IF p_capability NOT IN (
          'pos.orders.exceptions.read', 'pos.orders.cancel',
          'pos.orders.cancel.approve', 'pos.orders.exceptions.close'
        )
           OR p_employee_reference IS NOT NULL
           OR p_assurance_reference IS DISTINCT FROM p_membership_reference
           OR NOT public.access_control_business_authority_is_current(
             p_session_secret, p_actor_id, p_brand_id, p_branch_id,
             p_session_id, p_capability, p_authority_kind,
             p_membership_reference, p_authorized_at
           ) THEN
          RAISE EXCEPTION 'Current Order cancellation authority is required'
            USING ERRCODE = '42501';
        END IF;

        SELECT payments.* INTO v_payment
          FROM public.payments AS payments
          JOIN public.orders AS orders ON orders.id = payments.order_id
          JOIN public.branches AS branches
            ON branches.id = orders.branch_id AND branches.brand_id = p_brand_id
         WHERE payments.order_id = p_order_id
           AND orders.branch_id = p_branch_id;

        IF NOT FOUND THEN
          PERFORM 1
            FROM public.orders AS orders
            JOIN public.branches AS branches
              ON branches.id = orders.branch_id AND branches.brand_id = p_brand_id
           WHERE orders.id = p_order_id AND orders.branch_id = p_branch_id;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Order cancellation financial scope was not found'
              USING ERRCODE = 'P0002';
          END IF;
          RETURN QUERY SELECT 'unpaid'::varchar, 0::bigint, 'VND'::varchar,
            0::bigint, v_blockers;
          RETURN;
        END IF;

        IF v_payment.attempt_activity <> 'idle' OR EXISTS (
          SELECT 1 FROM public.payment_attempts AS attempts
           WHERE attempts.payment_id = v_payment.id
             AND attempts.status IN ('initiated', 'pending', 'unknown')
        ) THEN
          v_blockers := array_append(v_blockers, 'payment_outcome_unknown');
        END IF;
        IF EXISTS (
          SELECT 1 FROM public.payment_reconciliation_cases AS cases
           WHERE cases.payment_id = v_payment.id AND cases.status = 'open'
        ) THEN
          v_blockers := array_append(v_blockers, 'reconciliation_open');
        END IF;
        IF EXISTS (
          SELECT 1 FROM public.payment_refunds AS refunds
           WHERE refunds.payment_id = v_payment.id AND refunds.status <> 'succeeded'
        ) THEN
          v_blockers := array_append(v_blockers, 'refund_outstanding');
        END IF;
        SELECT COALESCE(sum(refunds.amount), 0)
          INTO v_successful_refund_amount
          FROM public.payment_refunds AS refunds
         WHERE refunds.payment_id = v_payment.id AND refunds.status = 'succeeded';

        RETURN QUERY SELECT
          CASE
            WHEN v_blockers && ARRAY['payment_outcome_unknown', 'reconciliation_open']::text[]
              THEN 'unknown'::varchar
            WHEN v_payment.successful_amount > 0 THEN 'paid'::varchar
            ELSE 'unpaid'::varchar
          END,
          GREATEST(v_payment.successful_amount - v_payment.refunded_amount, 0),
          v_payment.currency_code,
          v_successful_refund_amount,
          v_blockers;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.payment_order_cancellation_financial_snapshot(
        character varying, uuid, uuid, uuid, uuid, character varying,
        character varying, uuid, uuid, uuid, timestamp with time zone, uuid
      ) FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "The authority-checked cancellation financial boundary cannot be removed safely"
  end
end
