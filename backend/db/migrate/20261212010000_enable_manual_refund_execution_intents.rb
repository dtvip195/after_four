class EnableManualRefundExecutionIntents < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    execute <<~SQL
      LOCK TABLE public.payment_refunds,
        public.payment_refund_execution_attempts IN SHARE ROW EXCLUSIVE MODE
    SQL

    remove_check_constraint :payment_refund_execution_attempts,
      name: "payment_refund_execution_evidence_shape"
    add_check_constraint :payment_refund_execution_attempts, <<~SQL.squish,
      (outcome = 'succeeded' AND refund_method = 'cash_manual'
        AND evidence_digest ~ '^[0-9a-f]{64}$'
        AND external_reference_digest IS NULL AND failure_code IS NULL)
      OR (outcome = 'succeeded' AND refund_method = 'bank_transfer_manual'
        AND evidence_digest ~ '^[0-9a-f]{64}$'
        AND external_reference_digest ~ '^[0-9a-f]{64}$' AND failure_code IS NULL)
      OR (outcome = 'pending' AND refund_method = 'provider'
        AND evidence_digest IS NULL AND external_reference_digest IS NULL
        AND failure_code = 'provider_not_configured')
      OR (outcome = 'pending' AND refund_method IN ('cash_manual', 'bank_transfer_manual')
        AND evidence_digest IS NULL AND external_reference_digest IS NULL
        AND failure_code = 'manual_execution_pending')
      OR (outcome = 'failed' AND evidence_digest IS NULL
        AND external_reference_digest IS NULL
        AND failure_code IN ('manual_payout_interrupted', 'evidence_rejected',
          'provider_unavailable'))
    SQL
      name: "payment_refund_execution_evidence_shape"

    replace_execution_function!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Manual Refund execution intents are immutable financial history"
  end

  private

  def replace_execution_function!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.payment_record_refund_execution(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz,
        p_refund_id uuid, p_order_id uuid, p_attempt_id uuid, p_outcome varchar,
        p_evidence_digest varchar, p_external_reference_digest varchar,
        p_failure_code varchar, p_idempotency_key varchar, p_now timestamptz
      ) RETURNS TABLE(
        refund_id uuid, organization_id uuid, branch_id uuid, order_id uuid,
        payment_id uuid, amount bigint, currency_code varchar, refund_method varchar,
        refund_status varchar, requested_by_actor_id uuid, requested_at timestamptz,
        approved_at timestamptz, succeeded_at timestamptz,
        latest_failure_code varchar, replayed boolean
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_refund public.payment_refunds%ROWTYPE;
        v_payment public.payments%ROWTYPE;
        v_existing public.payment_refund_execution_attempts%ROWTYPE;
        v_next_status varchar;
        v_before_state varchar;
        v_after_state varchar;
      BEGIN
        IF p_capability <> 'pos.payments.refund.execute'
           OR NOT public.payment_refund_authority_is_current(
             p_session_secret, p_actor_id, p_organization_id, p_branch_id,
             p_session_id, p_correlation_id, p_capability, p_authority_kind,
             p_role_assignment_reference, p_employee_reference, p_assurance_reference,
             p_authorized_at
           ) THEN
          RAISE EXCEPTION 'Refund execution authority is invalid' USING ERRCODE = '42501';
        END IF;
        SELECT * INTO STRICT v_refund FROM public.payment_refunds AS refunds
         WHERE refunds.id = p_refund_id
           AND refunds.organization_id = p_organization_id
           AND refunds.branch_id = p_branch_id
           AND refunds.order_id = p_order_id
         FOR UPDATE;
        SELECT * INTO STRICT v_payment FROM public.payments AS payments
         WHERE payments.id = v_refund.payment_id
           AND payments.order_id = p_order_id
         FOR UPDATE;
        SELECT * INTO v_existing
          FROM public.payment_refund_execution_attempts AS attempts
         WHERE attempts.payment_refund_id = p_refund_id
           AND attempts.idempotency_key = p_idempotency_key;
        IF FOUND THEN
          IF v_existing.outcome <> p_outcome
             OR v_existing.evidence_digest IS DISTINCT FROM p_evidence_digest
             OR v_existing.external_reference_digest IS DISTINCT FROM p_external_reference_digest
             OR v_existing.failure_code IS DISTINCT FROM p_failure_code
             OR v_existing.actor_id <> p_actor_id THEN
            RAISE EXCEPTION 'Refund execution idempotency conflict' USING ERRCODE = '23505';
          END IF;
          RETURN QUERY SELECT
            v_refund.id, v_refund.organization_id, v_refund.branch_id,
            v_refund.order_id, v_refund.payment_id, v_refund.amount,
            v_refund.currency_code, v_refund.refund_method, v_refund.status,
            v_refund.requested_by_actor_id, v_refund.requested_at,
            v_refund.approved_at, v_refund.succeeded_at,
            v_refund.latest_failure_code, true;
          RETURN;
        END IF;
        IF v_refund.status NOT IN ('approved', 'execution_pending', 'failed') THEN
          RAISE EXCEPTION 'Refund cannot receive another execution result'
            USING ERRCODE = '23514';
        END IF;
        IF p_outcome = 'succeeded' AND v_refund.refund_method = 'cash_manual'
           AND p_evidence_digest ~ '^[0-9a-f]{64}$'
           AND p_external_reference_digest IS NULL AND p_failure_code IS NULL THEN
          v_next_status := 'succeeded';
        ELSIF p_outcome = 'succeeded' AND v_refund.refund_method = 'bank_transfer_manual'
           AND p_evidence_digest ~ '^[0-9a-f]{64}$'
           AND p_external_reference_digest ~ '^[0-9a-f]{64}$'
           AND p_failure_code IS NULL THEN
          v_next_status := 'succeeded';
        ELSIF p_outcome = 'pending' AND v_refund.refund_method = 'provider'
           AND p_evidence_digest IS NULL AND p_external_reference_digest IS NULL
           AND p_failure_code = 'provider_not_configured' THEN
          v_next_status := 'execution_pending';
        ELSIF p_outcome = 'pending'
           AND v_refund.refund_method IN ('cash_manual', 'bank_transfer_manual')
           AND p_evidence_digest IS NULL AND p_external_reference_digest IS NULL
           AND p_failure_code = 'manual_execution_pending' THEN
          IF v_refund.status NOT IN ('approved', 'failed') THEN
            RAISE EXCEPTION 'Refund cannot receive another execution result'
              USING ERRCODE = '23514';
          END IF;
          v_next_status := 'execution_pending';
        ELSIF p_outcome = 'failed'
           AND p_evidence_digest IS NULL AND p_external_reference_digest IS NULL
           AND p_failure_code IN (
             'manual_payout_interrupted', 'evidence_rejected', 'provider_unavailable'
           ) THEN
          v_next_status := 'failed';
        ELSE
          RAISE EXCEPTION 'Refund execution evidence is invalid' USING ERRCODE = '23514';
        END IF;
        v_before_state := jsonb_build_object(
          'amount', v_refund.amount, 'currency_code', v_refund.currency_code,
          'latest_failure_code', v_refund.latest_failure_code,
          'refund_method', v_refund.refund_method, 'status', v_refund.status
        )::text;
        INSERT INTO public.payment_refund_execution_attempts (
          id, payment_refund_id, payment_id, attempt_sequence, outcome,
          refund_method, evidence_digest, external_reference_digest, failure_code,
          idempotency_key, actor_id, session_id, correlation_id,
          role_assignment_reference, employee_reference, assurance_reference,
          capability, authority_kind, transaction_id, executed_at, created_at, updated_at
        ) VALUES (
          p_attempt_id, p_refund_id, v_refund.payment_id,
          COALESCE((SELECT max(attempt_sequence) + 1
            FROM public.payment_refund_execution_attempts
            WHERE payment_refund_id = p_refund_id), 1),
          p_outcome, v_refund.refund_method, p_evidence_digest,
          p_external_reference_digest, p_failure_code, p_idempotency_key,
          p_actor_id, p_session_id, p_correlation_id, p_role_assignment_reference,
          p_employee_reference, p_assurance_reference, p_capability,
          p_authority_kind, txid_current(), p_now, p_now, p_now
        );
        IF v_next_status = 'succeeded' THEN
          IF v_payment.funding_status NOT IN ('fully_paid', 'partially_refunded')
             OR v_payment.successful_amount <> v_payment.target_amount
             OR v_payment.refunded_amount + v_refund.amount > v_payment.successful_amount THEN
            RAISE EXCEPTION 'Refund amount exceeds the refundable balance'
              USING ERRCODE = '23514';
          END IF;
          UPDATE public.payments
             SET refunded_amount = refunded_amount + v_refund.amount,
                 funding_status = CASE
                   WHEN refunded_amount + v_refund.amount = successful_amount
                     THEN 'fully_refunded'
                   ELSE 'partially_refunded' END,
                 lock_version = lock_version + 1,
                 updated_at = p_now
           WHERE id = v_refund.payment_id;
        END IF;
        UPDATE public.payment_refunds
           SET status = v_next_status,
               succeeded_at = CASE WHEN v_next_status = 'succeeded' THEN p_now ELSE NULL END,
               latest_failure_code = p_failure_code,
               lock_version = lock_version + 1,
               updated_at = p_now
         WHERE id = p_refund_id RETURNING * INTO STRICT v_refund;
        v_after_state := jsonb_build_object(
          'amount', v_refund.amount, 'currency_code', v_refund.currency_code,
          'latest_failure_code', v_refund.latest_failure_code,
          'refund_method', v_refund.refund_method, 'status', v_refund.status
        )::text;
        PERFORM public.payment_append_refund_audit(
          'execution_' || p_outcome, p_organization_id, p_branch_id, p_order_id,
          v_refund.payment_id, p_refund_id, v_refund.amount, v_refund.currency_code,
          v_refund.refund_method, p_attempt_id, p_evidence_digest,
          p_external_reference_digest, p_failure_code, p_actor_id, p_session_id,
          p_correlation_id, p_capability, p_authority_kind,
          p_role_assignment_reference, p_employee_reference, p_assurance_reference,
          p_idempotency_key, v_before_state, v_after_state, p_now
        );
        RETURN QUERY SELECT
          v_refund.id, v_refund.organization_id, v_refund.branch_id,
          v_refund.order_id, v_refund.payment_id, v_refund.amount,
          v_refund.currency_code, v_refund.refund_method, v_refund.status,
          v_refund.requested_by_actor_id, v_refund.requested_at,
          v_refund.approved_at, v_refund.succeeded_at,
          v_refund.latest_failure_code, false;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact executable Refund is required' USING ERRCODE = '42501';
      END;
      $function$;
    SQL
  end
end
