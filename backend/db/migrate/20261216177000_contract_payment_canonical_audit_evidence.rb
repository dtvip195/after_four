class ContractPaymentCanonicalAuditEvidence < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      DROP FUNCTION public.payment_complete_settlement_transition(uuid, uuid, uuid);

      CREATE FUNCTION public.payment_complete_settlement_transition(
        p_context_id uuid,
        p_brand_audit_event_id uuid
      ) RETURNS boolean
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context public.payment_settlement_transition_contexts%ROWTYPE;
        v_audit public.brand_audit_events%ROWTYPE;
        v_preparation_reference varchar;
        v_review_reference varchar;
        v_receipt_matches boolean;
      BEGIN
        SELECT * INTO STRICT v_context
          FROM public.payment_settlement_transition_contexts AS contexts
         WHERE contexts.id = p_context_id
           AND contexts.backend_pid = pg_backend_pid()
           AND contexts.transaction_id = txid_current()
           AND contexts.applied_at IS NOT NULL
           AND contexts.completed_at IS NULL
         FOR UPDATE;

        SELECT * INTO STRICT v_audit
          FROM public.brand_audit_events AS events
         WHERE events.id = p_brand_audit_event_id;

        v_preparation_reference := v_audit.metadata->>'preparation_dispatch_reference';
        v_review_reference := v_audit.metadata->>'payment_review_case_reference';

        IF v_context.payment_method = 'cash' THEN
          SELECT public.audit_evidence_payment_settlement_receipt_matches(
            p_brand_audit_event_id, v_context.brand_id, v_context.actor_id,
            v_context.session_id, v_context.correlation_id, v_context.branch_id,
            v_context.order_id, v_context.payment_id, v_context.payment_attempt_id,
            CASE WHEN v_context.expected_attempt_status = 'failed'
              THEN 'payments.settlement.amount_mismatch'
              WHEN v_audit.event_type = 'payments.settlement.late_success_recorded'
              THEN 'payments.settlement.late_success_recorded'
              ELSE 'payments.settlement.confirmed' END,
            CASE WHEN v_context.expected_attempt_status = 'failed'
              THEN 'settlement_amount_mismatch'
              WHEN v_audit.event_type = 'payments.settlement.late_success_recorded'
              THEN 'settlement_late_success_recorded'
              ELSE 'settlement_confirmed' END,
            CASE WHEN v_context.expected_attempt_status = 'failed'
              THEN 'rejected' ELSE 'succeeded' END,
            v_context.capability, v_context.authority_kind,
            v_context.membership_reference, v_context.employee_reference,
            v_context.assurance_reference, v_context.requested_amount,
            v_context.currency_code, v_preparation_reference, v_review_reference,
            v_context.idempotency_key, v_context.expected_attempt_status,
            CASE WHEN v_context.expected_attempt_status = 'failed'
              THEN 'amount_mismatch' ELSE NULL END,
            v_context.decided_at, v_context.transaction_id
          ) INTO v_receipt_matches;
        ELSE
          SELECT public.audit_evidence_bank_settlement_receipt_matches(
            p_brand_audit_event_id, v_context.brand_id, v_context.actor_id,
            v_context.session_id, v_context.correlation_id, v_context.branch_id,
            v_context.order_id, v_context.payment_id, v_context.payment_attempt_id,
            v_context.capability, v_context.authority_kind,
            v_context.membership_reference, v_context.employee_reference,
            v_context.assurance_reference, v_context.requested_amount,
            v_context.currency_code, v_preparation_reference, v_review_reference,
            v_context.idempotency_key, v_context.decided_at, v_context.transaction_id,
            v_context.reconciliation_case_id
          ) INTO v_receipt_matches;
        END IF;

        IF NOT COALESCE(v_receipt_matches, false) THEN
          RAISE EXCEPTION 'Exact canonical Payment audit provenance is required'
            USING ERRCODE = '42501';
        END IF;

        UPDATE public.payment_settlement_transition_contexts
           SET brand_audit_event_id = p_brand_audit_event_id,
               completed_at = clock_timestamp(),
               updated_at = clock_timestamp()
         WHERE id = p_context_id
           AND brand_audit_event_id IS NULL;
        RETURN true;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'Applied settlement transition and exact financial Audit are required'
          USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.payment_complete_settlement_transition(uuid, uuid)
        FROM PUBLIC;

      CREATE OR REPLACE FUNCTION public.require_payment_settlement_transition_completion()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NOT EXISTS (
          SELECT 1 FROM public.payment_settlement_transition_contexts AS contexts
           WHERE contexts.id = NEW.id
             AND contexts.applied_at IS NOT NULL
             AND contexts.completed_at IS NOT NULL
             AND contexts.brand_audit_event_id IS NOT NULL
        )
           OR NOT EXISTS (
             SELECT 1 FROM public.payment_attempts AS attempts
              WHERE attempts.id = NEW.payment_attempt_id
                AND attempts.payment_id = NEW.payment_id
                AND attempts.idempotency_key = NEW.idempotency_key
                AND attempts.status = NEW.expected_attempt_status
           ) THEN
          RAISE EXCEPTION 'Settlement transition must persist canonical Audit and complete atomically'
            USING ERRCODE = '23514';
        END IF;
        RETURN NULL;
      END;
      $function$;
    SQL

    remove_foreign_key :payment_settlement_transition_contexts,
      column: :audit_event_id, if_exists: true
    remove_column :payment_settlement_transition_contexts, :audit_event_id,
      if_exists: true
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "duplicate legacy Payment audit evidence was intentionally removed"
  end
end
