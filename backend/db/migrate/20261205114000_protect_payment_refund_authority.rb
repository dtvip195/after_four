class ProtectPaymentRefundAuthority < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    create_refund_authority_helper!
    create_refund_audit_helper!
    create_request_function!
    create_approve_function!
    create_execution_context_function!
    create_execution_function!
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Protected refund authority must be retained"
  end

  private

  def create_refund_authority_helper!
    execute <<~SQL
      CREATE FUNCTION public.payment_refund_authority_is_current(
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
             'pos.payments.refund.request',
             'pos.payments.refund.approve',
             'pos.payments.refund.execute'
           )
           OR p_authority_kind NOT IN ('owner', 'branch_manager')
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
        IF (p_authority_kind = 'owner' AND
              (v_role.brand_id IS NOT NULL OR v_role.branch_id IS NOT NULL))
           OR (p_authority_kind = 'branch_manager' AND
              v_role.branch_id IS DISTINCT FROM p_branch_id) THEN
          RETURN false;
        END IF;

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
      REVOKE ALL ON FUNCTION public.payment_refund_authority_is_current(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
        uuid, uuid, uuid, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def create_refund_audit_helper!
    execute <<~SQL
      CREATE FUNCTION public.payment_append_refund_audit(
        p_operation varchar, p_organization_id uuid, p_branch_id uuid,
        p_order_id uuid, p_payment_id uuid, p_refund_id uuid,
        p_amount bigint, p_currency_code varchar, p_refund_method varchar,
        p_attempt_id uuid, p_evidence_digest varchar,
        p_external_reference_digest varchar, p_failure_code varchar,
        p_actor_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_idempotency_key varchar,
        p_before_state varchar, p_after_state varchar, p_occurred_at timestamptz
      ) RETURNS uuid
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_event_id uuid := gen_random_uuid();
        v_registration_id uuid;
        v_event_type varchar;
      BEGIN
        CASE p_operation
        WHEN 'refund_requested' THEN
          v_registration_id := 'c4000000-0000-4000-8000-000000000309'::uuid;
          v_event_type := 'payments.refund.requested';
        WHEN 'refund_approved' THEN
          v_registration_id := 'c4000000-0000-4000-8000-000000000310'::uuid;
          v_event_type := 'payments.refund.approved';
        WHEN 'execution_succeeded' THEN
          v_registration_id := 'c4000000-0000-4000-8000-000000000311'::uuid;
          v_event_type := 'payments.refund.execution_succeeded';
        WHEN 'execution_failed' THEN
          v_registration_id := 'c4000000-0000-4000-8000-000000000312'::uuid;
          v_event_type := 'payments.refund.execution_failed';
        WHEN 'execution_pending' THEN
          v_registration_id := 'c4000000-0000-4000-8000-000000000313'::uuid;
          v_event_type := 'payments.refund.execution_pending';
        ELSE
          RAISE EXCEPTION 'Refund audit operation is invalid' USING ERRCODE = '23514';
        END CASE;

        PERFORM * FROM public.audit_evidence_append_organization_event(
          v_event_id, p_organization_id, v_registration_id,
          'security_critical', 'payments.refunds',
          'payments/refunds/' || p_operation || '/' || p_refund_id::text || '/' ||
            encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex'),
          v_event_type, 1::smallint, p_occurred_at,
          p_actor_id, p_session_id, p_correlation_id, NULL::uuid,
          'payments.refund', p_refund_id, 'succeeded',
          jsonb_build_object(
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
            'refund_reference', p_refund_id::text,
            'amount', p_amount,
            'currency_code', p_currency_code,
            'refund_method', p_refund_method,
            'execution_attempt_reference', COALESCE(p_attempt_id::text, 'none'),
            'evidence_digest', COALESCE(p_evidence_digest, 'none'),
            'external_reference_digest', COALESCE(p_external_reference_digest, 'none'),
            'failure_code', COALESCE(p_failure_code, 'none'),
            'before_state', p_before_state,
            'before_state_digest', encode(sha256(convert_to(p_before_state, 'UTF8')), 'hex'),
            'after_state', p_after_state,
            'after_state_digest', encode(sha256(convert_to(p_after_state, 'UTF8')), 'hex')
          )
        );
        RETURN v_event_id;
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_append_refund_audit(
        varchar, uuid, uuid, uuid, uuid, uuid, bigint, varchar, varchar, uuid,
        varchar, varchar, varchar, uuid, uuid, uuid, varchar, varchar, uuid, uuid,
        uuid, varchar, varchar, varchar, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def create_request_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_request_refund(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz,
        p_refund_id uuid, p_order_id uuid, p_payment_id uuid, p_amount bigint,
        p_currency_code varchar, p_refund_method varchar,
        p_idempotency_key varchar, p_now timestamptz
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
        v_payment public.payments%ROWTYPE;
        v_refund public.payment_refunds%ROWTYPE;
        v_settlement_method varchar;
        v_pending_amount bigint;
        v_after_state varchar;
      BEGIN
        IF p_capability <> 'pos.payments.refund.request'
           OR NOT public.payment_refund_authority_is_current(
             p_session_secret, p_actor_id, p_organization_id, p_branch_id,
             p_session_id, p_correlation_id, p_capability, p_authority_kind,
             p_role_assignment_reference, p_employee_reference, p_assurance_reference,
             p_authorized_at
           ) OR p_amount <= 0 OR p_idempotency_key IS NULL OR p_idempotency_key = ''
           OR upper(p_currency_code) <> p_currency_code
           OR p_refund_method NOT IN ('cash_manual', 'bank_transfer_manual', 'provider') THEN
          RAISE EXCEPTION 'Refund request authority or input is invalid' USING ERRCODE = '42501';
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
         FOR UPDATE OF payments;

        SELECT attempts.method INTO STRICT v_settlement_method
          FROM public.payment_attempts AS attempts
         WHERE attempts.payment_id = p_payment_id
           AND attempts.status = 'succeeded';
        IF v_payment.funding_status NOT IN ('fully_paid', 'partially_refunded')
           OR v_payment.attempt_activity <> 'idle'
           OR v_payment.successful_amount <> v_payment.target_amount
           OR v_payment.currency_code <> p_currency_code
           OR p_refund_method <> (CASE v_settlement_method
             WHEN 'cash' THEN 'cash_manual'
             WHEN 'bank_transfer' THEN 'bank_transfer_manual'
             ELSE 'provider' END) THEN
          RAISE EXCEPTION 'Payment is not refundable' USING ERRCODE = '23514';
        END IF;

        SELECT * INTO v_refund FROM public.payment_refunds AS refunds
         WHERE refunds.organization_id = p_organization_id
           AND refunds.branch_id = p_branch_id
           AND refunds.request_idempotency_key = p_idempotency_key;
        IF FOUND THEN
          IF v_refund.payment_id <> p_payment_id
             OR v_refund.amount <> p_amount
             OR v_refund.currency_code <> p_currency_code
             OR v_refund.refund_method <> p_refund_method
             OR v_refund.requested_by_actor_id <> p_actor_id THEN
            RAISE EXCEPTION 'Refund request idempotency conflict' USING ERRCODE = '23505';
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

        SELECT COALESCE(sum(refunds.amount), 0) INTO v_pending_amount
          FROM public.payment_refunds AS refunds
         WHERE refunds.payment_id = p_payment_id
           AND refunds.status <> 'succeeded';
        IF v_payment.refunded_amount + v_pending_amount + p_amount >
             v_payment.successful_amount THEN
          RAISE EXCEPTION 'Refund amount exceeds the unreserved refundable balance'
            USING ERRCODE = '23514';
        END IF;

        INSERT INTO public.payment_refunds (
          id, organization_id, branch_id, order_id, payment_id, amount,
          currency_code, refund_method, status, request_idempotency_key,
          requested_by_actor_id, requested_at, created_at, updated_at
        ) VALUES (
          p_refund_id, p_organization_id, p_branch_id, p_order_id, p_payment_id,
          p_amount, p_currency_code, p_refund_method, 'requested',
          p_idempotency_key, p_actor_id, p_now, p_now, p_now
        ) RETURNING * INTO STRICT v_refund;
        v_after_state := jsonb_build_object(
          'amount', v_refund.amount,
          'currency_code', v_refund.currency_code,
          'latest_failure_code', NULL,
          'refund_method', v_refund.refund_method,
          'status', v_refund.status
        )::text;
        PERFORM public.payment_append_refund_audit(
          'refund_requested', p_organization_id, p_branch_id, p_order_id,
          p_payment_id, p_refund_id, p_amount, p_currency_code, p_refund_method,
          NULL::uuid, NULL::varchar, NULL::varchar, NULL::varchar,
          p_actor_id, p_session_id, p_correlation_id, p_capability, p_authority_kind,
          p_role_assignment_reference, p_employee_reference, p_assurance_reference,
          p_idempotency_key, 'null', v_after_state, p_now
        );
        RETURN QUERY SELECT
          v_refund.id, v_refund.organization_id, v_refund.branch_id,
          v_refund.order_id, v_refund.payment_id, v_refund.amount,
          v_refund.currency_code, v_refund.refund_method, v_refund.status,
          v_refund.requested_by_actor_id, v_refund.requested_at,
          v_refund.approved_at, v_refund.succeeded_at,
          v_refund.latest_failure_code, false;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact refundable Payment is required' USING ERRCODE = '42501';
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_request_refund(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid,
        timestamptz, uuid, uuid, uuid, bigint, varchar, varchar, varchar, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def create_approve_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_approve_refund(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz,
        p_refund_id uuid, p_order_id uuid, p_idempotency_key varchar,
        p_now timestamptz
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
        v_approval public.payment_refund_approvals%ROWTYPE;
        v_before_state varchar;
        v_after_state varchar;
      BEGIN
        IF p_capability <> 'pos.payments.refund.approve'
           OR NOT public.payment_refund_authority_is_current(
             p_session_secret, p_actor_id, p_organization_id, p_branch_id,
             p_session_id, p_correlation_id, p_capability, p_authority_kind,
             p_role_assignment_reference, p_employee_reference, p_assurance_reference,
             p_authorized_at
           ) THEN
          RAISE EXCEPTION 'Refund approval authority is invalid' USING ERRCODE = '42501';
        END IF;
        SELECT * INTO STRICT v_refund FROM public.payment_refunds AS refunds
         WHERE refunds.id = p_refund_id
           AND refunds.organization_id = p_organization_id
           AND refunds.branch_id = p_branch_id
           AND refunds.order_id = p_order_id
         FOR UPDATE;
        SELECT * INTO v_approval FROM public.payment_refund_approvals AS approvals
         WHERE approvals.payment_refund_id = p_refund_id;
        IF FOUND THEN
          IF v_approval.idempotency_key <> p_idempotency_key
             OR v_approval.actor_id <> p_actor_id THEN
            RAISE EXCEPTION 'Refund approval conflicts with existing evidence'
              USING ERRCODE = '23505';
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
        IF v_refund.status <> 'requested' THEN
          RAISE EXCEPTION 'Refund is not awaiting approval' USING ERRCODE = '23514';
        END IF;
        v_before_state := jsonb_build_object(
          'amount', v_refund.amount, 'currency_code', v_refund.currency_code,
          'latest_failure_code', NULL, 'refund_method', v_refund.refund_method,
          'status', v_refund.status
        )::text;
        INSERT INTO public.payment_refund_approvals (
          id, payment_refund_id, payment_id, actor_id, session_id, correlation_id,
          role_assignment_reference, employee_reference, assurance_reference,
          capability, authority_kind, idempotency_key, transaction_id,
          approved_at, created_at, updated_at
        ) VALUES (
          gen_random_uuid(), p_refund_id, v_refund.payment_id, p_actor_id,
          p_session_id, p_correlation_id, p_role_assignment_reference,
          p_employee_reference, p_assurance_reference, p_capability,
          p_authority_kind, p_idempotency_key, txid_current(), p_now, p_now, p_now
        );
        UPDATE public.payment_refunds
           SET status = 'approved', approved_at = p_now,
               lock_version = lock_version + 1, updated_at = p_now
         WHERE id = p_refund_id RETURNING * INTO STRICT v_refund;
        v_after_state := jsonb_build_object(
          'amount', v_refund.amount, 'currency_code', v_refund.currency_code,
          'latest_failure_code', NULL, 'refund_method', v_refund.refund_method,
          'status', v_refund.status
        )::text;
        PERFORM public.payment_append_refund_audit(
          'refund_approved', p_organization_id, p_branch_id, p_order_id,
          v_refund.payment_id, p_refund_id, v_refund.amount, v_refund.currency_code,
          v_refund.refund_method, NULL::uuid, NULL::varchar, NULL::varchar, NULL::varchar,
          p_actor_id, p_session_id, p_correlation_id, p_capability, p_authority_kind,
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
        RAISE EXCEPTION 'One exact Refund is required' USING ERRCODE = '42501';
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_approve_refund(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid,
        timestamptz, uuid, uuid, varchar, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def create_execution_context_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_refund_execution_context(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz,
        p_refund_id uuid, p_order_id uuid
      ) RETURNS TABLE(
        refund_id uuid, organization_id uuid, branch_id uuid, order_id uuid,
        payment_id uuid, amount bigint, currency_code varchar, refund_method varchar,
        refund_status varchar, requested_by_actor_id uuid, requested_at timestamptz,
        approved_at timestamptz, succeeded_at timestamptz,
        latest_failure_code varchar
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_refund public.payment_refunds%ROWTYPE;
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
           AND refunds.status IN ('approved', 'execution_pending', 'failed')
         FOR SHARE;
        RETURN QUERY SELECT
          v_refund.id, v_refund.organization_id, v_refund.branch_id,
          v_refund.order_id, v_refund.payment_id, v_refund.amount,
          v_refund.currency_code, v_refund.refund_method, v_refund.status,
          v_refund.requested_by_actor_id, v_refund.requested_at,
          v_refund.approved_at, v_refund.succeeded_at,
          v_refund.latest_failure_code;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One executable Refund is required' USING ERRCODE = '42501';
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_refund_execution_context(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid,
        timestamptz, uuid, uuid
      ) FROM PUBLIC;
    SQL
  end

  def create_execution_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_record_refund_execution(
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
      REVOKE ALL ON FUNCTION public.payment_record_refund_execution(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid,
        timestamptz, uuid, uuid, uuid, varchar, varchar, varchar, varchar, varchar,
        timestamptz
      ) FROM PUBLIC;
    SQL
  end
end
