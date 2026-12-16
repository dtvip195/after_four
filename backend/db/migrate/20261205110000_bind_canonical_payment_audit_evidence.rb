class BindCanonicalPaymentAuditEvidence < ActiveRecord::Migration[8.1]
  LOCK_TIMEOUT = "5s"
  STATEMENT_TIMEOUT = "30s"

  def up
    execute "SET LOCAL lock_timeout = '#{LOCK_TIMEOUT}'"
    execute "SET LOCAL statement_timeout = '#{STATEMENT_TIMEOUT}'"
    execute <<~SQL
      LOCK TABLE public.organization_audit_event_catalog,
        public.organization_audit_events,
        public.payment_settlement_transition_contexts IN SHARE ROW EXCLUSIVE MODE
    SQL

    execute Platform::AuditEvidence::Infrastructure::PosPaymentRegistrations.catalog_insert_sql(
      catalog_table: "public.organization_audit_event_catalog"
    )
    add_column :payment_settlement_transition_contexts, :organization_audit_event_id, :uuid
    add_foreign_key :payment_settlement_transition_contexts, :organization_audit_events,
      column: :organization_audit_event_id,
      name: "fk_payment_transition_organization_audit",
      on_delete: :restrict
    create_audit_receipt_contract!
    replace_completion_contract!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Canonical Payment financial evidence and provenance bindings must be retained"
  end

  private

  def create_audit_receipt_contract!
    execute <<~SQL
      CREATE FUNCTION public.audit_evidence_payment_settlement_receipt_matches(
        p_event_id uuid, p_organization_id uuid, p_actor_id uuid, p_session_id uuid,
        p_correlation_id uuid, p_branch_id uuid, p_order_id uuid, p_payment_id uuid,
        p_payment_attempt_id uuid, p_event_type varchar, p_operation varchar,
        p_outcome varchar, p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_amount bigint, p_currency_code varchar,
        p_preparation_reference varchar, p_review_reference varchar,
        p_idempotency_key varchar, p_attempt_status varchar, p_failure_code varchar,
        p_occurred_at timestamptz, p_transaction_id bigint
      ) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT EXISTS (
          SELECT 1
            FROM public.organization_audit_events AS events
           WHERE events.id = p_event_id
             AND events.organization_id = p_organization_id
             AND events.producer_key = 'payments.pos_operations'
             AND events.event_type = p_event_type
             AND events.event_version = 1
             AND events.actor_type = 'human'
             AND events.actor_user_id = p_actor_id
             AND events.actor_session_id = p_session_id
             AND events.correlation_id = p_correlation_id
             AND events.causation_id IS NULL
             AND events.target_type = 'payments.payment_attempt'
             AND events.target_id = p_payment_attempt_id
             AND events.occurred_at = p_occurred_at
             AND events.outcome = p_outcome
             AND events.idempotency_key =
               'payments/' || p_operation || '/' || p_payment_attempt_id || '/' ||
               encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex')
             AND events.metadata @> jsonb_build_object(
               'operation', p_operation,
               'branch_reference', p_branch_id::text,
               'capability', p_capability,
               'authority_kind', p_authority_kind,
               'role_assignment_reference', p_role_assignment_reference::text,
               'employee_reference', COALESCE(p_employee_reference::text, 'none'),
               'assurance_reference', COALESCE(p_assurance_reference::text, 'none'),
               'authorization_reference', p_correlation_id::text,
               'order_reference', p_order_id::text,
               'payment_reference', p_payment_id::text,
               'payment_attempt_reference', p_payment_attempt_id::text,
               'method', 'cash',
               'amount', p_amount,
               'currency_code', p_currency_code,
               'preparation_dispatch_reference', p_preparation_reference,
               'payment_review_case_reference', p_review_reference
             )
             AND events.metadata->>'before_state_digest' = encode(
               sha256(convert_to(events.metadata->>'before_state', 'UTF8')), 'hex'
             )
             AND events.metadata->>'after_state_digest' = encode(
               sha256(convert_to(events.metadata->>'after_state', 'UTF8')), 'hex'
             )
             AND (events.metadata->>'after_state')::jsonb = jsonb_build_object(
               'status', p_attempt_status,
               'requested_amount', p_amount,
               'confirmed_amount', p_amount,
               'currency_code', p_currency_code,
               'failure_code', p_failure_code
             )
             AND events.xmin::text::bigint = mod(p_transaction_id, 4294967296)
        );
      $function$;

      REVOKE ALL ON FUNCTION public.audit_evidence_payment_settlement_receipt_matches(
        uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
        varchar, varchar, varchar, uuid, uuid, uuid, bigint, varchar, varchar,
        varchar, varchar, varchar, varchar, timestamptz, bigint
      ) FROM PUBLIC;
    SQL
  end

  def replace_completion_contract!
    execute <<~SQL
      CREATE FUNCTION public.payment_complete_settlement_transition(
        p_context_id uuid, p_audit_event_id uuid, p_organization_audit_event_id uuid
      )
      RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context public.payment_settlement_transition_contexts%ROWTYPE;
        v_audit public.audit_events%ROWTYPE;
        v_expected_event_type varchar;
        v_expected_operation varchar;
        v_expected_outcome varchar;
        v_expected_stable_key varchar;
        v_preparation_reference varchar;
        v_review_reference varchar;
      BEGIN
        SELECT * INTO STRICT v_context
          FROM public.payment_settlement_transition_contexts AS contexts
         WHERE contexts.id = p_context_id
           AND contexts.backend_pid = pg_backend_pid()
           AND contexts.transaction_id = txid_current()
           AND contexts.applied_at IS NOT NULL
           AND contexts.completed_at IS NULL
         FOR UPDATE;
        SELECT * INTO STRICT v_audit FROM public.audit_events AS events
         WHERE events.id = p_audit_event_id;
        IF v_context.expected_attempt_status = 'failed' THEN
          v_expected_event_type := 'payments.settlement.amount_mismatch';
          v_expected_operation := 'settlement_amount_mismatch';
          v_expected_outcome := 'rejected';
          v_preparation_reference := 'none';
          v_review_reference := 'none';
        ELSIF v_audit.event_type = 'payment.confirmed' THEN
          v_expected_event_type := 'payments.settlement.confirmed';
          v_expected_operation := 'settlement_confirmed';
          v_expected_outcome := 'succeeded';
          v_preparation_reference := v_audit.metadata->>'preparation_dispatch_id';
          v_review_reference := 'none';
        ELSIF v_audit.event_type = 'payment.late_success_recorded' THEN
          v_expected_event_type := 'payments.settlement.late_success_recorded';
          v_expected_operation := 'settlement_late_success_recorded';
          v_expected_outcome := 'succeeded';
          v_preparation_reference := 'none';
          v_review_reference := v_audit.metadata->>'review_case_id';
        ELSE
          RAISE EXCEPTION 'Exact Payment audit provenance is required'
            USING ERRCODE = '42501';
        END IF;
        v_expected_stable_key := 'payments/' || v_expected_operation || '/' ||
          v_context.payment_attempt_id::text || '/' ||
          encode(sha256(convert_to(v_context.idempotency_key, 'UTF8')), 'hex');

        IF v_audit.branch_id IS DISTINCT FROM v_context.branch_id
           OR v_audit.actor_type <> 'user'
           OR v_audit.actor_id IS DISTINCT FROM v_context.actor_id
           OR v_audit.subject_type <> 'PaymentAttempt'
           OR v_audit.subject_id IS DISTINCT FROM v_context.payment_attempt_id
           OR v_audit.request_id IS DISTINCT FROM v_context.correlation_id::text
           OR v_audit.occurred_at IS DISTINCT FROM v_context.decided_at
           OR v_audit.created_at IS DISTINCT FROM v_context.decided_at
           OR v_audit.idempotency_key IS DISTINCT FROM (
             CASE WHEN v_context.expected_attempt_status = 'failed'
               THEN 'payment.amount_mismatch:' || v_context.order_id::text || ':' || v_context.idempotency_key
               ELSE 'payment.confirmed:' || v_context.order_id::text || ':' || v_context.idempotency_key
             END
           )
           OR NOT (
             v_audit.metadata @> jsonb_build_object(
               'method', 'cash', 'currency_code', v_context.currency_code
             )
           )
           OR (
             v_context.expected_attempt_status = 'failed' AND (
               v_audit.event_type <> 'payment.amount_mismatch'
               OR NOT (v_audit.metadata @> jsonb_build_object(
                 'received_amount', v_context.requested_amount
               ))
             )
           )
           OR (
             v_context.expected_attempt_status = 'succeeded' AND NOT (
               v_audit.metadata @> jsonb_build_object('amount', v_context.requested_amount)
               AND (
                 v_audit.event_type = 'payment.confirmed'
                 AND EXISTS (
                   SELECT 1 FROM public.preparation_dispatches AS dispatches
                    WHERE dispatches.id = (v_audit.metadata->>'preparation_dispatch_id')::uuid
                      AND dispatches.order_id = v_context.order_id
                      AND dispatches.payment_id = v_context.payment_id
                 )
                 OR v_audit.event_type = 'payment.late_success_recorded'
                 AND EXISTS (
                   SELECT 1 FROM public.payment_review_cases AS reviews
                    WHERE reviews.id = (v_audit.metadata->>'review_case_id')::uuid
                      AND reviews.order_id = v_context.order_id
                      AND reviews.payment_id = v_context.payment_id
                      AND reviews.payment_attempt_id = v_context.payment_attempt_id
                 )
               )
             )
           )
           OR NOT public.audit_evidence_payment_settlement_receipt_matches(
             p_organization_audit_event_id, v_context.organization_id, v_context.actor_id,
             v_context.session_id, v_context.correlation_id, v_context.branch_id,
             v_context.order_id, v_context.payment_id, v_context.payment_attempt_id,
             v_expected_event_type, v_expected_operation, v_expected_outcome,
             v_context.capability, v_context.authority_kind,
             v_context.role_assignment_reference, v_context.employee_reference,
             v_context.assurance_reference, v_context.requested_amount,
             v_context.currency_code, v_preparation_reference, v_review_reference,
             v_context.idempotency_key, v_context.expected_attempt_status,
             CASE WHEN v_context.expected_attempt_status = 'failed'
               THEN 'amount_mismatch' ELSE NULL END,
             v_context.decided_at, v_context.transaction_id
           ) THEN
          RAISE EXCEPTION 'Exact canonical Payment audit provenance is required'
            USING ERRCODE = '42501';
        END IF;

        UPDATE public.payment_settlement_transition_contexts
           SET audit_event_id = p_audit_event_id,
               organization_audit_event_id = p_organization_audit_event_id,
               completed_at = clock_timestamp(), updated_at = clock_timestamp()
         WHERE id = p_context_id
           AND audit_event_id IS NULL
           AND organization_audit_event_id IS NULL;
        RETURN true;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'Applied settlement transition and exact financial Audits are required'
          USING ERRCODE = '42501';
      END;
      $function$;

      CREATE OR REPLACE FUNCTION public.require_payment_settlement_transition_completion()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NOT EXISTS (
          SELECT 1 FROM public.payment_settlement_transition_contexts AS contexts
           WHERE contexts.id = NEW.id
             AND contexts.applied_at IS NOT NULL
             AND contexts.completed_at IS NOT NULL
             AND contexts.audit_event_id IS NOT NULL
             AND contexts.organization_audit_event_id IS NOT NULL
        )
           OR NOT EXISTS (
             SELECT 1 FROM public.payment_attempts AS attempts
              WHERE attempts.id = NEW.payment_attempt_id
                AND attempts.payment_id = NEW.payment_id
                AND attempts.idempotency_key = NEW.idempotency_key
                AND attempts.status = NEW.expected_attempt_status
           ) THEN
          RAISE EXCEPTION 'Settlement transition must persist both Audits and complete atomically'
            USING ERRCODE = '23514';
        END IF;
        RETURN NULL;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.payment_complete_settlement_transition(uuid, uuid, uuid)
        FROM PUBLIC;
      DROP FUNCTION public.payment_complete_settlement_transition(uuid, uuid);
    SQL
  end
end
