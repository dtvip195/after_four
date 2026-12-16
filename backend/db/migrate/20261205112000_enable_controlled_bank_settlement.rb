class EnableControlledBankSettlement < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    execute Platform::AuditEvidence::Infrastructure::PosPaymentBankSettlementRegistration
      .catalog_insert_sql(catalog_table: "public.organization_audit_event_catalog")
    alter_settlement_context!
    create_financial_authority_helper!
    create_reconciliation_functions!
    replace_settlement_functions!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Controlled bank settlement audit authority must be retained"
  end

  private

  def alter_settlement_context!
    add_column :payment_settlement_transition_contexts, :payment_method, :string,
      null: false, default: "cash"
    add_column :payment_settlement_transition_contexts, :reconciliation_case_id, :uuid
    add_foreign_key :payment_settlement_transition_contexts, :payment_reconciliation_cases,
      column: [ :reconciliation_case_id, :payment_id ],
      primary_key: [ :id, :payment_id ],
      name: "fk_payment_transition_reconciliation_case",
      on_delete: :restrict
    remove_check_constraint :payment_settlement_transition_contexts,
      name: "payment_settlement_transition_authority_valid"
    add_check_constraint :payment_settlement_transition_contexts,
      <<~SQL.squish,
        authority_kind IN ('owner', 'branch_manager', 'staff')
        AND expected_attempt_status IN ('succeeded', 'failed')
        AND producer = 'payments.confirm_settlement'
        AND (
          (payment_method = 'cash'
            AND capability = 'pos.payments.cash.confirm'
            AND reconciliation_case_id IS NULL)
          OR
          (payment_method = 'bank_transfer'
            AND capability = 'pos.payments.reconciliation.approve'
            AND reconciliation_case_id IS NOT NULL
            AND expected_attempt_status = 'succeeded')
        )
      SQL
      name: "payment_settlement_transition_authority_valid"
  end

  def create_financial_authority_helper!
    execute <<~SQL
      CREATE FUNCTION public.payment_financial_authority_is_current(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_now timestamptz := clock_timestamp();
        v_role public.role_assignments%ROWTYPE;
      BEGIN
        IF p_correlation_id IS NULL
           OR p_capability NOT IN (
             'pos.payments.cash.confirm',
             'pos.payments.evidence.submit',
             'pos.payments.bank.observe',
             'pos.payments.reconciliation.approve'
           )
           OR p_authority_kind NOT IN ('owner', 'branch_manager', 'staff')
           OR p_authorized_at > v_now
           OR p_authorized_at < v_now - interval '5 minutes' THEN
          RETURN false;
        END IF;

        PERFORM 1
          FROM public.authentication_sessions AS sessions
          JOIN public.users AS users ON users.id = sessions.user_id
         WHERE sessions.id = p_session_id
           AND sessions.user_id = p_actor_id
           AND sessions.secret_verifier_digest = encode(
             sha256(convert_to(p_session_secret, 'UTF8')), 'hex'
           )
           AND sessions.revoked_at IS NULL
           AND v_now < sessions.idle_expires_at
           AND v_now < sessions.absolute_expires_at
           AND users.organization_id = p_organization_id
           AND users.status = 'active'
         FOR SHARE OF sessions, users;
        IF NOT FOUND THEN
          RETURN false;
        END IF;

        SELECT roles.* INTO STRICT v_role
          FROM public.role_assignments AS roles
         WHERE roles.id = p_role_assignment_reference
           AND roles.user_id = p_actor_id
           AND roles.organization_id = p_organization_id
           AND roles.role_code = p_authority_kind
           AND roles.effective_from <= v_now
           AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
           AND (roles.terminated_at IS NULL OR roles.terminated_at > v_now)
         FOR SHARE;
        IF (p_authority_kind = 'owner' AND (v_role.brand_id IS NOT NULL OR v_role.branch_id IS NOT NULL))
          OR (p_authority_kind <> 'owner' AND v_role.branch_id IS DISTINCT FROM p_branch_id) THEN
          RETURN false;
        END IF;

        IF p_authority_kind = 'staff' THEN
          IF p_capability NOT IN (
               'pos.payments.cash.confirm', 'pos.payments.evidence.submit'
             )
             OR p_assurance_reference IS NOT NULL THEN
            RETURN false;
          END IF;
        ELSE
          PERFORM 1 FROM public.session_mfa_assurances AS assurances
           WHERE assurances.id = p_assurance_reference
             AND assurances.session_id = p_session_id
             AND assurances.user_id = p_actor_id
             AND assurances.organization_id = p_organization_id
             AND assurances.action_code = p_capability
             AND assurances.branch_id IS NOT DISTINCT FROM
               CASE WHEN p_authority_kind = 'owner' THEN NULL ELSE p_branch_id END
             AND assurances.verified_at <= v_now
             AND assurances.expires_at > v_now
             AND assurances.invalidated_at IS NULL
           FOR SHARE;
          IF NOT FOUND THEN
            RETURN false;
          END IF;
        END IF;

        IF p_authority_kind = 'owner' THEN
          RETURN p_employee_reference IS NULL;
        END IF;
        PERFORM 1
          FROM public.user_employee_links AS links
          JOIN public.employees AS employees
            ON employees.id = links.employee_id
           AND employees.organization_id = links.organization_id
          JOIN public.employee_branch_assignments AS assignments
            ON assignments.employee_id = employees.id
           AND assignments.organization_id = employees.organization_id
         WHERE links.user_id = p_actor_id
           AND links.employee_id = p_employee_reference
           AND links.organization_id = p_organization_id
           AND links.effective_from <= v_now
           AND (links.effective_until IS NULL OR links.effective_until > v_now)
           AND (links.terminated_at IS NULL OR links.terminated_at > v_now)
           AND assignments.branch_id = p_branch_id
           AND assignments.effective_from <= v_now
           AND (assignments.effective_until IS NULL OR assignments.effective_until > v_now)
           AND (assignments.terminated_at IS NULL OR assignments.terminated_at > v_now)
         FOR SHARE OF links, employees, assignments;
        RETURN FOUND;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RETURN false;
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_financial_authority_is_current(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
        uuid, uuid, uuid, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def create_reconciliation_functions!
    create_reference_state_function!
    create_record_evidence_function!
    create_approve_case_function!
    create_decide_case_function!
  end

  def create_reference_state_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_reconciliation_reference_state(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz,
        p_payment_id uuid, p_external_reference_digest varchar
      ) RETURNS TABLE(duplicate_reference boolean, conflicting_reference boolean)
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NOT public.payment_financial_authority_is_current(
          p_session_secret, p_actor_id, p_organization_id, p_branch_id,
          p_session_id, p_correlation_id, p_capability, p_authority_kind,
          p_role_assignment_reference, p_employee_reference, p_assurance_reference,
          p_authorized_at
        ) THEN
          RAISE EXCEPTION 'Current financial authority is required' USING ERRCODE = '42501';
        END IF;
        PERFORM 1
          FROM public.payments AS payments
          JOIN public.orders AS orders ON orders.id = payments.order_id
          JOIN public.branches AS branches ON branches.id = orders.branch_id
          JOIN public.brands AS brands ON brands.id = branches.brand_id
         WHERE payments.id = p_payment_id
           AND branches.id = p_branch_id
           AND brands.organization_id = p_organization_id;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Payment reconciliation scope is invalid' USING ERRCODE = '42501';
        END IF;
        RETURN QUERY SELECT
          EXISTS (
            SELECT 1 FROM public.payment_reconciliation_evidence AS evidence
             WHERE evidence.organization_id = p_organization_id
               AND evidence.external_reference_digest = p_external_reference_digest
               AND evidence.source_type = 'bank_observation'
               AND evidence.payment_id <> p_payment_id
          ),
          EXISTS (
            SELECT 1 FROM public.payment_reconciliation_evidence AS evidence
             WHERE evidence.organization_id = p_organization_id
               AND evidence.external_reference_digest = p_external_reference_digest
               AND evidence.source_type = 'bank_observation'
               AND evidence.payment_id = p_payment_id
          );
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_reconciliation_reference_state(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
        uuid, uuid, uuid, timestamptz, uuid, varchar
      ) FROM PUBLIC;
    SQL
  end

  def create_record_evidence_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_record_reconciliation_evidence(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz,
        p_evidence_id uuid, p_case_id uuid, p_payment_id uuid,
        p_source_type varchar, p_classification varchar, p_amount bigint,
        p_currency_code varchar, p_external_reference_digest varchar,
        p_evidence_digest varchar, p_idempotency_key varchar, p_order_id uuid,
        p_observed_at timestamptz, p_now timestamptz
      ) RETURNS TABLE(
        case_id uuid, evidence_id uuid, organization_id uuid, branch_id uuid,
        order_id uuid, payment_id uuid, source_type varchar, classification varchar,
        amount bigint, currency_code varchar, external_reference_digest varchar,
        evidence_digest varchar, recorded_by_actor_id uuid, observed_at timestamptz,
        case_status varchar, opened_by_actor_id uuid, opened_at timestamptz,
        resolved_at timestamptz, replayed boolean
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_payment public.payments%ROWTYPE;
        v_existing public.payment_reconciliation_evidence%ROWTYPE;
        v_case public.payment_reconciliation_cases%ROWTYPE;
        v_expected_classification varchar;
        v_event_id uuid := gen_random_uuid();
        v_before_state varchar := 'null';
        v_after_state varchar;
      BEGIN
        IF NOT public.payment_financial_authority_is_current(
          p_session_secret, p_actor_id, p_organization_id, p_branch_id,
          p_session_id, p_correlation_id, p_capability, p_authority_kind,
          p_role_assignment_reference, p_employee_reference, p_assurance_reference,
          p_authorized_at
        ) OR (p_source_type = 'customer_claim' AND p_capability <> 'pos.payments.evidence.submit')
          OR (p_source_type = 'bank_observation' AND p_capability <> 'pos.payments.bank.observe')
          OR p_source_type NOT IN ('customer_claim', 'bank_observation') THEN
          RAISE EXCEPTION 'Payment evidence authority is invalid' USING ERRCODE = '42501';
        END IF;

        SELECT * INTO v_existing FROM public.payment_reconciliation_evidence AS evidence
         WHERE evidence.organization_id = p_organization_id
           AND evidence.branch_id = p_branch_id
           AND evidence.idempotency_key = p_idempotency_key;
        IF FOUND THEN
          IF v_existing.order_id IS DISTINCT FROM p_order_id
             OR v_existing.payment_id IS DISTINCT FROM p_payment_id
             OR v_existing.source_type IS DISTINCT FROM p_source_type
             OR v_existing.amount IS DISTINCT FROM p_amount
             OR v_existing.currency_code IS DISTINCT FROM upper(p_currency_code)
             OR v_existing.external_reference_digest IS DISTINCT FROM p_external_reference_digest
             OR v_existing.evidence_digest IS DISTINCT FROM p_evidence_digest THEN
            RAISE EXCEPTION 'Payment evidence idempotency conflict' USING ERRCODE = '23505';
          END IF;
          SELECT * INTO STRICT v_case FROM public.payment_reconciliation_cases AS cases
           WHERE cases.evidence_id = v_existing.id;
          RETURN QUERY SELECT
            v_case.id, v_existing.id, v_existing.organization_id, v_existing.branch_id,
            v_existing.order_id, v_existing.payment_id, v_existing.source_type,
            v_existing.classification, v_existing.amount, v_existing.currency_code,
            v_existing.external_reference_digest, v_existing.evidence_digest,
            v_existing.recorded_by_actor_id, v_existing.observed_at, v_case.status,
            v_case.opened_by_actor_id, v_case.opened_at, v_case.resolved_at, true;
          RETURN;
        END IF;

        SELECT payments.* INTO STRICT v_payment
          FROM public.payments AS payments
          JOIN public.orders AS orders ON orders.id = payments.order_id
          JOIN public.branches AS branches ON branches.id = orders.branch_id
          JOIN public.brands AS brands ON brands.id = branches.brand_id
         WHERE payments.id = p_payment_id
           AND payments.order_id = p_order_id
           AND branches.id = p_branch_id
           AND brands.organization_id = p_organization_id
         FOR SHARE OF payments, orders, branches, brands;

        v_expected_classification := CASE
          WHEN p_source_type = 'customer_claim' THEN 'claim_only'
          WHEN EXISTS (
            SELECT 1 FROM public.payment_reconciliation_evidence AS evidence
             WHERE evidence.organization_id = p_organization_id
               AND evidence.external_reference_digest = p_external_reference_digest
               AND evidence.source_type = 'bank_observation'
               AND evidence.payment_id = p_payment_id
          ) THEN 'conflict'
          WHEN EXISTS (
            SELECT 1 FROM public.payment_reconciliation_evidence AS evidence
             WHERE evidence.organization_id = p_organization_id
               AND evidence.external_reference_digest = p_external_reference_digest
               AND evidence.source_type = 'bank_observation'
               AND evidence.payment_id <> p_payment_id
          ) THEN 'duplicate'
          WHEN upper(p_currency_code) <> v_payment.currency_code THEN 'conflict'
          WHEN p_amount < v_payment.target_amount THEN 'underpayment'
          WHEN p_amount > v_payment.target_amount THEN 'overpayment'
          ELSE 'exact'
        END;
        IF p_classification IS DISTINCT FROM v_expected_classification
           OR p_amount <= 0
           OR p_external_reference_digest !~ '^[0-9a-f]{64}$'
           OR p_evidence_digest !~ '^[0-9a-f]{64}$' THEN
          RAISE EXCEPTION 'Payment evidence classification is invalid' USING ERRCODE = '42501';
        END IF;

        INSERT INTO public.payment_reconciliation_evidence (
          id, organization_id, branch_id, order_id, payment_id, source_type,
          classification, amount, currency_code, external_reference_digest,
          evidence_digest, idempotency_key, recorded_by_actor_id, observed_at,
          created_at, updated_at
        ) VALUES (
          p_evidence_id, p_organization_id, p_branch_id, p_order_id, p_payment_id,
          p_source_type, v_expected_classification, p_amount, upper(p_currency_code),
          p_external_reference_digest, p_evidence_digest, p_idempotency_key,
          p_actor_id, p_observed_at, p_now, p_now
        );
        INSERT INTO public.payment_reconciliation_cases (
          id, organization_id, branch_id, order_id, payment_id, evidence_id,
          classification, status, opened_by_actor_id, opened_at, lock_version,
          created_at, updated_at
        ) VALUES (
          p_case_id, p_organization_id, p_branch_id, p_order_id, p_payment_id,
          p_evidence_id, v_expected_classification, 'open', p_actor_id, p_now, 0,
          p_now, p_now
        ) RETURNING * INTO STRICT v_case;

        v_after_state := jsonb_build_object(
          'classification', v_expected_classification,
          'evidence_id', p_evidence_id::text,
          'status', 'open'
        )::text;
        PERFORM * FROM public.audit_evidence_append_organization_event(
          v_event_id, p_organization_id,
          'c4000000-0000-4000-8000-000000000304'::uuid,
          'security_critical', 'payments.reconciliation',
          'payments/reconciliation/evidence_recorded/' || p_case_id::text || '/' ||
            encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex'),
          'payments.reconciliation.evidence_recorded', 1::smallint, p_now,
          p_actor_id, p_session_id, p_correlation_id, NULL::uuid,
          'payments.reconciliation_case', p_case_id, 'succeeded',
          jsonb_build_object(
            'operation', 'evidence_recorded',
            'branch_reference', p_branch_id::text,
            'capability', p_capability,
            'authority_kind', p_authority_kind,
            'role_assignment_reference', p_role_assignment_reference::text,
            'employee_reference', COALESCE(p_employee_reference::text, 'none'),
            'assurance_reference', COALESCE(p_assurance_reference::text, 'none'),
            'authorization_reference', p_correlation_id::text,
            'order_reference', p_order_id::text,
            'payment_reference', p_payment_id::text,
            'reconciliation_case_reference', p_case_id::text,
            'evidence_reference', p_evidence_id::text,
            'source_type', p_source_type,
            'classification', v_expected_classification,
            'amount', p_amount,
            'currency_code', upper(p_currency_code),
            'external_reference_digest', p_external_reference_digest,
            'reason_digest', 'none',
            'before_state', v_before_state,
            'before_state_digest', encode(sha256(convert_to(v_before_state, 'UTF8')), 'hex'),
            'after_state', v_after_state,
            'after_state_digest', encode(sha256(convert_to(v_after_state, 'UTF8')), 'hex')
          )
        );

        RETURN QUERY SELECT
          v_case.id, p_evidence_id, p_organization_id, p_branch_id, p_order_id,
          p_payment_id, p_source_type, v_expected_classification, p_amount,
          upper(p_currency_code)::varchar, p_external_reference_digest, p_evidence_digest,
          p_actor_id, p_observed_at, v_case.status, v_case.opened_by_actor_id,
          v_case.opened_at, v_case.resolved_at, false;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Payment reconciliation scope is required'
          USING ERRCODE = '42501';
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_record_reconciliation_evidence(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid,
        timestamptz, uuid, uuid, uuid, varchar, varchar, bigint, varchar, varchar,
        varchar, varchar, uuid, timestamptz, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def create_approve_case_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_approve_reconciliation_case(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz,
        p_case_id uuid, p_order_id uuid, p_idempotency_key varchar, p_now timestamptz
      ) RETURNS TABLE(
        case_id uuid, evidence_id uuid, organization_id uuid, branch_id uuid,
        order_id uuid, payment_id uuid, source_type varchar, classification varchar,
        amount bigint, currency_code varchar, external_reference_digest varchar,
        evidence_digest varchar, recorded_by_actor_id uuid, observed_at timestamptz,
        case_status varchar, opened_by_actor_id uuid, opened_at timestamptz,
        resolved_at timestamptz, replayed boolean
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_case public.payment_reconciliation_cases%ROWTYPE;
        v_evidence public.payment_reconciliation_evidence%ROWTYPE;
        v_payment public.payments%ROWTYPE;
        v_existing public.payment_reconciliation_decisions%ROWTYPE;
        v_event_id uuid := gen_random_uuid();
        v_reason_digest varchar := encode(
          sha256(convert_to('exact-bank-evidence-approved', 'UTF8')), 'hex'
        );
        v_before_state varchar;
        v_after_state varchar;
      BEGIN
        IF p_capability <> 'pos.payments.reconciliation.approve'
           OR NOT public.payment_financial_authority_is_current(
             p_session_secret, p_actor_id, p_organization_id, p_branch_id,
             p_session_id, p_correlation_id, p_capability, p_authority_kind,
             p_role_assignment_reference, p_employee_reference, p_assurance_reference,
             p_authorized_at
           ) THEN
          RAISE EXCEPTION 'Reconciliation approval authority is invalid'
            USING ERRCODE = '42501';
        END IF;

        SELECT * INTO STRICT v_case FROM public.payment_reconciliation_cases AS cases
         WHERE cases.id = p_case_id
           AND cases.organization_id = p_organization_id
           AND cases.branch_id = p_branch_id
           AND cases.order_id = p_order_id
         FOR UPDATE;
        SELECT * INTO STRICT v_evidence FROM public.payment_reconciliation_evidence AS evidence
         WHERE evidence.id = v_case.evidence_id
           AND evidence.payment_id = v_case.payment_id
         FOR SHARE;
        SELECT * INTO STRICT v_payment FROM public.payments AS payments
         WHERE payments.id = v_case.payment_id
           AND payments.order_id = p_order_id
         FOR UPDATE;

        SELECT * INTO v_existing FROM public.payment_reconciliation_decisions AS decisions
         WHERE decisions.payment_reconciliation_case_id = p_case_id
           AND decisions.idempotency_key = p_idempotency_key;
        IF FOUND THEN
          IF v_existing.decision <> 'approved'
             OR v_existing.actor_id IS DISTINCT FROM p_actor_id THEN
            RAISE EXCEPTION 'Reconciliation decision idempotency conflict'
              USING ERRCODE = '23505';
          END IF;
          RETURN QUERY SELECT
            v_case.id, v_evidence.id, v_case.organization_id, v_case.branch_id,
            v_case.order_id, v_case.payment_id, v_evidence.source_type,
            v_case.classification, v_evidence.amount, v_evidence.currency_code,
            v_evidence.external_reference_digest, v_evidence.evidence_digest,
            v_evidence.recorded_by_actor_id, v_evidence.observed_at, v_case.status,
            v_case.opened_by_actor_id, v_case.opened_at, v_case.resolved_at, true;
          RETURN;
        END IF;

        IF v_case.status <> 'open'
           OR v_case.classification <> 'exact'
           OR v_evidence.source_type <> 'bank_observation'
           OR v_evidence.classification <> 'exact'
           OR v_evidence.amount <> v_payment.target_amount
           OR v_evidence.currency_code <> v_payment.currency_code
           OR v_payment.funding_status <> 'unpaid'
           OR v_payment.attempt_activity <> 'idle'
           OR v_payment.successful_amount <> 0
           OR (
             SELECT count(*) FROM public.payment_reconciliation_evidence AS evidence
              WHERE evidence.organization_id = p_organization_id
                AND evidence.external_reference_digest = v_evidence.external_reference_digest
                AND evidence.source_type = 'bank_observation'
           ) <> 1 THEN
          RAISE EXCEPTION 'Only exact unique bank evidence may settle a Payment'
            USING ERRCODE = '23514';
        END IF;

        v_before_state := jsonb_build_object(
          'classification', v_case.classification,
          'evidence_id', v_case.evidence_id::text,
          'status', 'open'
        )::text;
        INSERT INTO public.payment_reconciliation_decisions (
          id, payment_reconciliation_case_id, payment_id, evidence_id,
          decision_sequence, decision, reason_digest, idempotency_key,
          actor_id, session_id, correlation_id, role_assignment_reference,
          employee_reference, assurance_reference, capability, authority_kind,
          transaction_id, decided_at, created_at, updated_at
        ) VALUES (
          gen_random_uuid(), p_case_id, v_case.payment_id, v_evidence.id,
          COALESCE((
            SELECT max(decision_sequence) + 1
              FROM public.payment_reconciliation_decisions
             WHERE payment_reconciliation_case_id = p_case_id
          ), 1),
          'approved', v_reason_digest, p_idempotency_key, p_actor_id, p_session_id,
          p_correlation_id, p_role_assignment_reference, p_employee_reference,
          p_assurance_reference, p_capability, p_authority_kind, txid_current(),
          p_now, p_now, p_now
        );
        UPDATE public.payment_reconciliation_cases
           SET status = 'approved', resolved_at = p_now,
               lock_version = lock_version + 1, updated_at = p_now
         WHERE id = p_case_id
         RETURNING * INTO STRICT v_case;
        v_after_state := jsonb_build_object(
          'classification', v_case.classification,
          'evidence_id', v_case.evidence_id::text,
          'status', 'approved'
        )::text;

        PERFORM * FROM public.audit_evidence_append_organization_event(
          v_event_id, p_organization_id,
          'c4000000-0000-4000-8000-000000000305'::uuid,
          'security_critical', 'payments.reconciliation',
          'payments/reconciliation/case_approved/' || p_case_id::text || '/' ||
            encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex'),
          'payments.reconciliation.approved', 1::smallint, p_now,
          p_actor_id, p_session_id, p_correlation_id, NULL::uuid,
          'payments.reconciliation_case', p_case_id, 'succeeded',
          jsonb_build_object(
            'operation', 'case_approved',
            'branch_reference', p_branch_id::text,
            'capability', p_capability,
            'authority_kind', p_authority_kind,
            'role_assignment_reference', p_role_assignment_reference::text,
            'employee_reference', COALESCE(p_employee_reference::text, 'none'),
            'assurance_reference', COALESCE(p_assurance_reference::text, 'none'),
            'authorization_reference', p_correlation_id::text,
            'order_reference', p_order_id::text,
            'payment_reference', v_case.payment_id::text,
            'reconciliation_case_reference', p_case_id::text,
            'evidence_reference', v_evidence.id::text,
            'source_type', v_evidence.source_type,
            'classification', v_case.classification,
            'amount', v_evidence.amount,
            'currency_code', v_evidence.currency_code,
            'external_reference_digest', v_evidence.external_reference_digest,
            'reason_digest', v_reason_digest,
            'before_state', v_before_state,
            'before_state_digest', encode(sha256(convert_to(v_before_state, 'UTF8')), 'hex'),
            'after_state', v_after_state,
            'after_state_digest', encode(sha256(convert_to(v_after_state, 'UTF8')), 'hex')
          )
        );

        RETURN QUERY SELECT
          v_case.id, v_evidence.id, v_case.organization_id, v_case.branch_id,
          v_case.order_id, v_case.payment_id, v_evidence.source_type,
          v_case.classification, v_evidence.amount, v_evidence.currency_code,
          v_evidence.external_reference_digest, v_evidence.evidence_digest,
          v_evidence.recorded_by_actor_id, v_evidence.observed_at, v_case.status,
          v_case.opened_by_actor_id, v_case.opened_at, v_case.resolved_at, false;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Reconciliation Case is required' USING ERRCODE = '42501';
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_approve_reconciliation_case(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid,
        timestamptz, uuid, uuid, varchar, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def replace_settlement_functions!
    create_bank_audit_receipt_function!
    replace_open_settlement_function!
    replace_apply_settlement_function!
    replace_complete_settlement_function!
  end

  def create_decide_case_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_decide_reconciliation_case(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz,
        p_case_id uuid, p_order_id uuid, p_decision varchar,
        p_reason_digest varchar, p_idempotency_key varchar, p_now timestamptz
      ) RETURNS TABLE(
        case_id uuid, evidence_id uuid, organization_id uuid, branch_id uuid,
        order_id uuid, payment_id uuid, source_type varchar, classification varchar,
        amount bigint, currency_code varchar, external_reference_digest varchar,
        evidence_digest varchar, recorded_by_actor_id uuid, observed_at timestamptz,
        case_status varchar, opened_by_actor_id uuid, opened_at timestamptz,
        resolved_at timestamptz, replayed boolean
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_case public.payment_reconciliation_cases%ROWTYPE;
        v_evidence public.payment_reconciliation_evidence%ROWTYPE;
        v_existing public.payment_reconciliation_decisions%ROWTYPE;
        v_event_id uuid := gen_random_uuid();
        v_registration_id uuid;
        v_event_type varchar;
        v_operation varchar;
        v_expected_status varchar;
        v_next_status varchar;
        v_before_state varchar;
        v_after_state varchar;
      BEGIN
        IF p_capability <> 'pos.payments.reconciliation.approve'
           OR NOT public.payment_financial_authority_is_current(
             p_session_secret, p_actor_id, p_organization_id, p_branch_id,
             p_session_id, p_correlation_id, p_capability, p_authority_kind,
             p_role_assignment_reference, p_employee_reference, p_assurance_reference,
             p_authorized_at
           ) THEN
          RAISE EXCEPTION 'Reconciliation decision authority is invalid'
            USING ERRCODE = '42501';
        END IF;

        IF p_decision = 'rejected' THEN
          v_registration_id := 'c4000000-0000-4000-8000-000000000306'::uuid;
          v_event_type := 'payments.reconciliation.rejected';
          v_operation := 'case_rejected';
          v_expected_status := 'open';
          v_next_status := 'rejected';
          IF p_reason_digest NOT IN (
            encode(sha256(convert_to('evidence_unverified', 'UTF8')), 'hex'),
            encode(sha256(convert_to('amount_discrepancy', 'UTF8')), 'hex'),
            encode(sha256(convert_to('duplicate_or_conflicting_evidence', 'UTF8')), 'hex'),
            encode(sha256(convert_to('operator_review_completed', 'UTF8')), 'hex')
          ) THEN
            RAISE EXCEPTION 'Reconciliation rejection reason is invalid'
              USING ERRCODE = '23514';
          END IF;
        ELSIF p_decision = 'reopened' THEN
          v_registration_id := 'c4000000-0000-4000-8000-000000000307'::uuid;
          v_event_type := 'payments.reconciliation.reopened';
          v_operation := 'case_reopened';
          v_expected_status := 'rejected';
          v_next_status := 'open';
          IF p_reason_digest NOT IN (
            encode(sha256(convert_to('new_evidence_expected', 'UTF8')), 'hex'),
            encode(sha256(convert_to('review_correction', 'UTF8')), 'hex')
          ) THEN
            RAISE EXCEPTION 'Reconciliation reopening reason is invalid'
              USING ERRCODE = '23514';
          END IF;
        ELSE
          RAISE EXCEPTION 'Reconciliation decision is invalid' USING ERRCODE = '23514';
        END IF;

        SELECT * INTO STRICT v_case FROM public.payment_reconciliation_cases AS cases
         WHERE cases.id = p_case_id
           AND cases.organization_id = p_organization_id
           AND cases.branch_id = p_branch_id
           AND cases.order_id = p_order_id
         FOR UPDATE;
        SELECT * INTO STRICT v_evidence FROM public.payment_reconciliation_evidence AS evidence
         WHERE evidence.id = v_case.evidence_id
           AND evidence.payment_id = v_case.payment_id
         FOR SHARE;

        SELECT * INTO v_existing FROM public.payment_reconciliation_decisions AS decisions
         WHERE decisions.payment_reconciliation_case_id = p_case_id
           AND decisions.idempotency_key = p_idempotency_key;
        IF FOUND THEN
          IF v_existing.decision <> p_decision
             OR v_existing.reason_digest <> p_reason_digest
             OR v_existing.actor_id IS DISTINCT FROM p_actor_id THEN
            RAISE EXCEPTION 'Reconciliation decision idempotency conflict'
              USING ERRCODE = '23505';
          END IF;
          RETURN QUERY SELECT
            v_case.id, v_evidence.id, v_case.organization_id, v_case.branch_id,
            v_case.order_id, v_case.payment_id, v_evidence.source_type,
            v_case.classification, v_evidence.amount, v_evidence.currency_code,
            v_evidence.external_reference_digest, v_evidence.evidence_digest,
            v_evidence.recorded_by_actor_id, v_evidence.observed_at, v_case.status,
            v_case.opened_by_actor_id, v_case.opened_at, v_case.resolved_at, true;
          RETURN;
        END IF;

        IF v_case.status <> v_expected_status THEN
          RAISE EXCEPTION 'Reconciliation Case transition is invalid'
            USING ERRCODE = '23514';
        END IF;

        v_before_state := jsonb_build_object(
          'classification', v_case.classification,
          'evidence_id', v_case.evidence_id::text,
          'status', v_case.status
        )::text;
        INSERT INTO public.payment_reconciliation_decisions (
          id, payment_reconciliation_case_id, payment_id, evidence_id,
          decision_sequence, decision, reason_digest, idempotency_key,
          actor_id, session_id, correlation_id, role_assignment_reference,
          employee_reference, assurance_reference, capability, authority_kind,
          transaction_id, decided_at, created_at, updated_at
        ) VALUES (
          gen_random_uuid(), p_case_id, v_case.payment_id, v_evidence.id,
          COALESCE((
            SELECT max(decision_sequence) + 1
              FROM public.payment_reconciliation_decisions
             WHERE payment_reconciliation_case_id = p_case_id
          ), 1),
          p_decision, p_reason_digest, p_idempotency_key, p_actor_id, p_session_id,
          p_correlation_id, p_role_assignment_reference, p_employee_reference,
          p_assurance_reference, p_capability, p_authority_kind, txid_current(),
          p_now, p_now, p_now
        );
        UPDATE public.payment_reconciliation_cases
           SET status = v_next_status,
               resolved_at = CASE WHEN v_next_status = 'rejected' THEN p_now ELSE NULL END,
               lock_version = lock_version + 1,
               updated_at = p_now
         WHERE id = p_case_id
         RETURNING * INTO STRICT v_case;
        v_after_state := jsonb_build_object(
          'classification', v_case.classification,
          'evidence_id', v_case.evidence_id::text,
          'status', v_case.status
        )::text;

        PERFORM * FROM public.audit_evidence_append_organization_event(
          v_event_id, p_organization_id, v_registration_id,
          'security_critical', 'payments.reconciliation',
          'payments/reconciliation/' || v_operation || '/' || p_case_id::text || '/' ||
            encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex'),
          v_event_type, 1::smallint, p_now,
          p_actor_id, p_session_id, p_correlation_id, NULL::uuid,
          'payments.reconciliation_case', p_case_id, 'succeeded',
          jsonb_build_object(
            'operation', v_operation,
            'branch_reference', p_branch_id::text,
            'capability', p_capability,
            'authority_kind', p_authority_kind,
            'role_assignment_reference', p_role_assignment_reference::text,
            'employee_reference', COALESCE(p_employee_reference::text, 'none'),
            'assurance_reference', COALESCE(p_assurance_reference::text, 'none'),
            'authorization_reference', p_correlation_id::text,
            'order_reference', p_order_id::text,
            'payment_reference', v_case.payment_id::text,
            'reconciliation_case_reference', p_case_id::text,
            'evidence_reference', v_evidence.id::text,
            'source_type', v_evidence.source_type,
            'classification', v_case.classification,
            'amount', v_evidence.amount,
            'currency_code', v_evidence.currency_code,
            'external_reference_digest', v_evidence.external_reference_digest,
            'reason_digest', p_reason_digest,
            'before_state', v_before_state,
            'before_state_digest', encode(sha256(convert_to(v_before_state, 'UTF8')), 'hex'),
            'after_state', v_after_state,
            'after_state_digest', encode(sha256(convert_to(v_after_state, 'UTF8')), 'hex')
          )
        );

        RETURN QUERY SELECT
          v_case.id, v_evidence.id, v_case.organization_id, v_case.branch_id,
          v_case.order_id, v_case.payment_id, v_evidence.source_type,
          v_case.classification, v_evidence.amount, v_evidence.currency_code,
          v_evidence.external_reference_digest, v_evidence.evidence_digest,
          v_evidence.recorded_by_actor_id, v_evidence.observed_at, v_case.status,
          v_case.opened_by_actor_id, v_case.opened_at, v_case.resolved_at, false;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Reconciliation Case is required' USING ERRCODE = '42501';
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_decide_reconciliation_case(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid,
        timestamptz, uuid, uuid, varchar, varchar, varchar, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def create_bank_audit_receipt_function!
    execute <<~SQL
      CREATE FUNCTION public.audit_evidence_bank_settlement_receipt_matches(
        p_event_id uuid, p_organization_id uuid, p_actor_id uuid, p_session_id uuid,
        p_correlation_id uuid, p_branch_id uuid, p_order_id uuid, p_payment_id uuid,
        p_payment_attempt_id uuid, p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_amount bigint, p_currency_code varchar,
        p_preparation_reference varchar, p_review_reference varchar,
        p_idempotency_key varchar, p_occurred_at timestamptz, p_transaction_id bigint,
        p_reconciliation_case_id uuid
      ) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT EXISTS (
          SELECT 1 FROM public.organization_audit_events AS events
           WHERE events.id = p_event_id
             AND events.organization_id = p_organization_id
             AND events.producer_key = 'payments.pos_operations'
             AND events.event_type = 'payments.bank_settlement.confirmed'
             AND events.event_version = 1
             AND events.actor_type = 'human'
             AND events.actor_user_id = p_actor_id
             AND events.actor_session_id = p_session_id
             AND events.correlation_id = p_correlation_id
             AND events.causation_id IS NULL
             AND events.target_type = 'payments.payment_attempt'
             AND events.target_id = p_payment_attempt_id
             AND events.occurred_at = p_occurred_at
             AND events.outcome = 'succeeded'
             AND events.idempotency_key =
               'payments/bank_settlement_confirmed/' || p_payment_attempt_id || '/' ||
               encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex')
             AND events.metadata @> jsonb_build_object(
               'operation', 'bank_settlement_confirmed',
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
               'method', 'bank_transfer',
               'amount', p_amount,
               'currency_code', p_currency_code,
               'preparation_dispatch_reference', p_preparation_reference,
               'payment_review_case_reference', p_review_reference,
               'reconciliation_case_reference', p_reconciliation_case_id::text
             )
             AND events.metadata->>'before_state_digest' = encode(
               sha256(convert_to(events.metadata->>'before_state', 'UTF8')), 'hex'
             )
             AND events.metadata->>'after_state_digest' = encode(
               sha256(convert_to(events.metadata->>'after_state', 'UTF8')), 'hex'
             )
             AND (events.metadata->>'after_state')::jsonb = jsonb_build_object(
               'status', 'succeeded',
               'requested_amount', p_amount,
               'confirmed_amount', p_amount,
               'currency_code', p_currency_code,
               'failure_code', NULL
             )
             AND events.xmin::text::bigint = mod(p_transaction_id, 4294967296)
        );
      $function$;
      REVOKE ALL ON FUNCTION public.audit_evidence_bank_settlement_receipt_matches(
        uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
        uuid, uuid, uuid, bigint, varchar, varchar, varchar, varchar, timestamptz,
        bigint, uuid
      ) FROM PUBLIC;
    SQL
  end

  def replace_open_settlement_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_open_settlement_transition(
        p_session_secret varchar, p_order_id uuid, p_payment_id uuid,
        p_requested_amount bigint, p_currency_code varchar, p_idempotency_key varchar,
        p_attempt_id uuid, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid,
        p_session_id uuid, p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_correlation_id uuid, p_authorized_at timestamptz,
        p_method varchar, p_reconciliation_case_id uuid
      ) RETURNS TABLE(context_id uuid, decided_at timestamptz, replayed boolean)
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context_id uuid := gen_random_uuid();
        v_now timestamptz := clock_timestamp();
        v_payment public.payments%ROWTYPE;
        v_existing public.payment_attempts%ROWTYPE;
      BEGIN
        IF NOT public.payment_financial_authority_is_current(
          p_session_secret, p_actor_id, p_organization_id, p_branch_id,
          p_session_id, p_correlation_id, p_capability, p_authority_kind,
          p_role_assignment_reference, p_employee_reference, p_assurance_reference,
          p_authorized_at
        ) OR NOT (
          p_method = 'cash'
          AND p_capability = 'pos.payments.cash.confirm'
          AND p_reconciliation_case_id IS NULL
          OR p_method = 'bank_transfer'
          AND p_capability = 'pos.payments.reconciliation.approve'
          AND p_reconciliation_case_id IS NOT NULL
        ) OR p_idempotency_key IS NULL OR p_idempotency_key = ''
          OR p_requested_amount <= 0 THEN
          RAISE EXCEPTION 'Payment settlement operation is not approved' USING ERRCODE = '42501';
        END IF;

        PERFORM 1
          FROM public.branches AS branches
          JOIN public.brands AS brands ON brands.id = branches.brand_id
          JOIN public.orders AS orders ON orders.branch_id = branches.id
         WHERE orders.id = p_order_id
           AND orders.status = 'confirmed'
           AND branches.id = p_branch_id
           AND brands.organization_id = p_organization_id
         FOR SHARE OF branches, brands, orders;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Settlement Order scope is invalid' USING ERRCODE = '42501';
        END IF;

        SELECT * INTO STRICT v_payment FROM public.payments AS payments
         WHERE payments.id = p_payment_id AND payments.order_id = p_order_id
         FOR UPDATE;
        IF p_method = 'bank_transfer' AND NOT EXISTS (
          SELECT 1
            FROM public.payment_reconciliation_cases AS cases
            JOIN public.payment_reconciliation_evidence AS evidence
              ON evidence.id = cases.evidence_id AND evidence.payment_id = cases.payment_id
            JOIN public.payment_reconciliation_decisions AS decisions
              ON decisions.payment_reconciliation_case_id = cases.id
             AND decisions.payment_id = cases.payment_id
           WHERE cases.id = p_reconciliation_case_id
             AND cases.payment_id = p_payment_id
             AND cases.organization_id = p_organization_id
             AND cases.branch_id = p_branch_id
             AND cases.order_id = p_order_id
             AND cases.status = 'approved'
             AND cases.classification = 'exact'
             AND evidence.source_type = 'bank_observation'
             AND evidence.classification = 'exact'
             AND evidence.amount = p_requested_amount
             AND evidence.amount = v_payment.target_amount
             AND evidence.currency_code = upper(p_currency_code)
             AND evidence.currency_code = v_payment.currency_code
             AND decisions.decision = 'approved'
             AND decisions.actor_id = p_actor_id
             AND decisions.session_id = p_session_id
             AND decisions.correlation_id = p_correlation_id
             AND decisions.capability = p_capability
             AND decisions.transaction_id = txid_current()
        ) THEN
          RAISE EXCEPTION 'Current exact bank reconciliation approval is required'
            USING ERRCODE = '42501';
        END IF;

        SELECT * INTO v_existing FROM public.payment_attempts AS attempts
         WHERE attempts.payment_id = p_payment_id
           AND attempts.idempotency_key = p_idempotency_key
         FOR SHARE;
        IF FOUND THEN
          IF v_existing.method <> p_method
             OR v_existing.requested_amount IS DISTINCT FROM p_requested_amount
             OR v_existing.currency_code IS DISTINCT FROM upper(p_currency_code) THEN
            RAISE EXCEPTION 'Settlement idempotency key conflicts with prior evidence'
              USING ERRCODE = '23505';
          END IF;
          RETURN QUERY SELECT NULL::uuid, v_existing.confirmed_at, true;
          RETURN;
        END IF;
        IF v_payment.funding_status <> 'unpaid'
           OR v_payment.attempt_activity <> 'idle'
           OR v_payment.successful_amount <> 0 THEN
          IF v_payment.funding_status <> 'unpaid' OR v_payment.successful_amount <> 0 THEN
            RAISE EXCEPTION 'Payment is already settled' USING ERRCODE = 'P0001';
          END IF;
          RAISE EXCEPTION 'Payment result is unresolved' USING ERRCODE = 'P0001';
        END IF;

        INSERT INTO public.payment_settlement_transition_contexts (
          id, backend_pid, transaction_id, organization_id, branch_id, order_id,
          payment_id, payment_attempt_id, actor_id, session_id, role_assignment_reference,
          employee_reference, assurance_reference, correlation_id, capability, authority_kind,
          requested_amount, currency_code, idempotency_key, expected_attempt_status,
          payment_method, reconciliation_case_id, authorized_at, decided_at,
          created_at, updated_at
        ) VALUES (
          v_context_id, pg_backend_pid(), txid_current(), p_organization_id, p_branch_id,
          p_order_id, p_payment_id, p_attempt_id, p_actor_id, p_session_id,
          p_role_assignment_reference, p_employee_reference, p_assurance_reference,
          p_correlation_id, p_capability, p_authority_kind, p_requested_amount,
          upper(p_currency_code), p_idempotency_key,
          CASE WHEN p_requested_amount = v_payment.target_amount
                 AND upper(p_currency_code) = v_payment.currency_code
               THEN 'succeeded' ELSE 'failed' END,
          p_method, p_reconciliation_case_id, p_authorized_at, v_now, v_now, v_now
        );
        RETURN QUERY SELECT v_context_id, v_now, false;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact settlement authorization context is required'
          USING ERRCODE = '42501';
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_open_settlement_transition(
        varchar, uuid, uuid, bigint, varchar, varchar, uuid, uuid, uuid, uuid,
        uuid, varchar, varchar, uuid, uuid, uuid, uuid, timestamptz, varchar, uuid
      ) FROM PUBLIC;
      DROP FUNCTION public.payment_open_settlement_transition(
        varchar, uuid, uuid, bigint, varchar, varchar, uuid, uuid, uuid, uuid,
        uuid, varchar, varchar, uuid, uuid, uuid, uuid, timestamptz
      );
    SQL
  end

  def replace_apply_settlement_function!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.payment_apply_settlement_transition(
        p_context_id uuid, p_attempt_id uuid, p_method varchar, p_status varchar,
        p_requested_amount bigint, p_confirmed_amount bigint, p_currency_code varchar,
        p_idempotency_key varchar, p_actor_id uuid, p_confirmed_at timestamptz,
        p_failure_code varchar, p_funding_status varchar, p_successful_amount bigint,
        p_refunded_amount bigint, p_fully_settled_at timestamptz
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context public.payment_settlement_transition_contexts%ROWTYPE;
        v_payment public.payments%ROWTYPE;
      BEGIN
        SELECT * INTO STRICT v_context
          FROM public.payment_settlement_transition_contexts AS contexts
         WHERE contexts.id = p_context_id
           AND contexts.backend_pid = pg_backend_pid()
           AND contexts.transaction_id = txid_current()
           AND contexts.applied_at IS NULL
         FOR UPDATE;
        SELECT * INTO STRICT v_payment FROM public.payments AS payments
         WHERE payments.id = v_context.payment_id FOR UPDATE;

        IF p_attempt_id IS DISTINCT FROM v_context.payment_attempt_id
           OR p_method IS DISTINCT FROM v_context.payment_method
           OR p_status IS DISTINCT FROM v_context.expected_attempt_status
           OR p_requested_amount IS DISTINCT FROM v_context.requested_amount
           OR p_confirmed_amount IS DISTINCT FROM v_context.requested_amount
           OR p_currency_code IS DISTINCT FROM v_context.currency_code
           OR p_idempotency_key IS DISTINCT FROM v_context.idempotency_key
           OR p_actor_id IS DISTINCT FROM v_context.actor_id
           OR p_confirmed_at IS DISTINCT FROM v_context.decided_at
           OR (p_status = 'succeeded' AND (
             p_failure_code IS NOT NULL OR p_funding_status <> 'fully_paid'
             OR p_successful_amount IS DISTINCT FROM v_payment.target_amount
             OR p_fully_settled_at IS DISTINCT FROM v_context.decided_at
           ))
           OR (p_status = 'failed' AND (
             v_context.payment_method <> 'cash'
             OR p_failure_code <> 'amount_mismatch' OR p_funding_status <> 'unpaid'
             OR p_successful_amount <> 0 OR p_fully_settled_at IS NOT NULL
           ))
           OR p_refunded_amount <> 0 THEN
          RAISE EXCEPTION 'Payment settlement persistence does not match authorized decision'
            USING ERRCODE = '42501';
        END IF;

        INSERT INTO public.payment_attempts (
          id, payment_id, method, status, requested_amount, confirmed_amount,
          currency_code, idempotency_key, confirmed_by_actor_id, confirmed_at,
          failure_code, created_at, updated_at
        ) VALUES (
          p_attempt_id, v_context.payment_id, p_method, p_status, p_requested_amount,
          p_confirmed_amount, p_currency_code, p_idempotency_key, p_actor_id,
          p_confirmed_at, p_failure_code, v_context.decided_at, v_context.decided_at
        );
        UPDATE public.payment_settlement_transition_contexts
           SET applied_at = clock_timestamp(), updated_at = clock_timestamp()
         WHERE id = p_context_id;
        UPDATE public.payments
           SET funding_status = p_funding_status,
               attempt_activity = 'idle',
               successful_amount = p_successful_amount,
               refunded_amount = p_refunded_amount,
               fully_settled_at = p_fully_settled_at,
               lock_version = lock_version + 1,
               updated_at = v_context.decided_at
         WHERE id = v_context.payment_id;
        RETURN true;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact current settlement transition is required'
          USING ERRCODE = '42501';
      END;
      $function$;
    SQL
  end

  def replace_complete_settlement_function!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.payment_complete_settlement_transition(
        p_context_id uuid, p_audit_event_id uuid, p_organization_audit_event_id uuid
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context public.payment_settlement_transition_contexts%ROWTYPE;
        v_audit public.audit_events%ROWTYPE;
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
        SELECT * INTO STRICT v_audit FROM public.audit_events AS events
         WHERE events.id = p_audit_event_id;

        IF v_context.expected_attempt_status = 'failed' THEN
          v_preparation_reference := 'none';
          v_review_reference := 'none';
        ELSIF v_audit.event_type = 'payment.confirmed' THEN
          v_preparation_reference := v_audit.metadata->>'preparation_dispatch_id';
          v_review_reference := 'none';
        ELSIF v_audit.event_type = 'payment.late_success_recorded' THEN
          v_preparation_reference := 'none';
          v_review_reference := v_audit.metadata->>'review_case_id';
        ELSE
          RAISE EXCEPTION 'Exact Payment audit provenance is required' USING ERRCODE = '42501';
        END IF;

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
           OR NOT (v_audit.metadata @> jsonb_build_object(
             'method', v_context.payment_method,
             'currency_code', v_context.currency_code
           ))
           OR (v_context.expected_attempt_status = 'failed' AND (
             v_context.payment_method <> 'cash'
             OR v_audit.event_type <> 'payment.amount_mismatch'
             OR NOT (v_audit.metadata @> jsonb_build_object(
               'received_amount', v_context.requested_amount
             ))
           ))
           OR (v_context.expected_attempt_status = 'succeeded' AND NOT (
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
           )) THEN
          RAISE EXCEPTION 'Exact Payment audit provenance is required' USING ERRCODE = '42501';
        END IF;

        IF v_context.payment_method = 'cash' THEN
          SELECT public.audit_evidence_payment_settlement_receipt_matches(
            p_organization_audit_event_id, v_context.organization_id, v_context.actor_id,
            v_context.session_id, v_context.correlation_id, v_context.branch_id,
            v_context.order_id, v_context.payment_id, v_context.payment_attempt_id,
            CASE WHEN v_context.expected_attempt_status = 'failed'
              THEN 'payments.settlement.amount_mismatch'
              WHEN v_audit.event_type = 'payment.late_success_recorded'
              THEN 'payments.settlement.late_success_recorded'
              ELSE 'payments.settlement.confirmed' END,
            CASE WHEN v_context.expected_attempt_status = 'failed'
              THEN 'settlement_amount_mismatch'
              WHEN v_audit.event_type = 'payment.late_success_recorded'
              THEN 'settlement_late_success_recorded'
              ELSE 'settlement_confirmed' END,
            CASE WHEN v_context.expected_attempt_status = 'failed' THEN 'rejected' ELSE 'succeeded' END,
            v_context.capability, v_context.authority_kind,
            v_context.role_assignment_reference, v_context.employee_reference,
            v_context.assurance_reference, v_context.requested_amount,
            v_context.currency_code, v_preparation_reference, v_review_reference,
            v_context.idempotency_key, v_context.expected_attempt_status,
            CASE WHEN v_context.expected_attempt_status = 'failed' THEN 'amount_mismatch' ELSE NULL END,
            v_context.decided_at, v_context.transaction_id
          ) INTO v_receipt_matches;
        ELSE
          SELECT public.audit_evidence_bank_settlement_receipt_matches(
            p_organization_audit_event_id, v_context.organization_id, v_context.actor_id,
            v_context.session_id, v_context.correlation_id, v_context.branch_id,
            v_context.order_id, v_context.payment_id, v_context.payment_attempt_id,
            v_context.capability, v_context.authority_kind,
            v_context.role_assignment_reference, v_context.employee_reference,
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
    SQL
  end
end
