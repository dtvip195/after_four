class AddProtectedPaymentActivityRead < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    create_review_authority_helper!
    create_activity_function!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Protected financial activity authority must be retained"
  end

  private

  def create_review_authority_helper!
    execute <<~SQL
      CREATE FUNCTION public.payment_review_authority_is_current(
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
           OR p_capability <> 'pos.payments.review.read'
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
      REVOKE ALL ON FUNCTION public.payment_review_authority_is_current(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
        uuid, uuid, uuid, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def create_activity_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_list_activity(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz,
        p_order_id uuid, p_cursor_occurred_at timestamptz,
        p_cursor_activity_type varchar, p_cursor_id uuid, p_limit integer
      ) RETURNS TABLE(
        activity_id uuid, activity_type varchar, occurred_at timestamptz,
        status varchar, method varchar, amount bigint, currency_code varchar,
        actor_id uuid, related_id uuid, failure_code varchar
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_payment_id uuid;
      BEGIN
        IF NOT public.payment_review_authority_is_current(
          p_session_secret, p_actor_id, p_organization_id, p_branch_id,
          p_session_id, p_correlation_id, p_capability, p_authority_kind,
          p_role_assignment_reference, p_employee_reference, p_assurance_reference,
          p_authorized_at
        ) OR p_limit NOT BETWEEN 1 AND 101
          OR (p_cursor_occurred_at IS NULL) <> (p_cursor_activity_type IS NULL)
          OR (p_cursor_occurred_at IS NULL) <> (p_cursor_id IS NULL)
          OR (p_cursor_activity_type IS NOT NULL AND p_cursor_activity_type NOT IN (
            'payment_attempt', 'payment_reconciliation_decision',
            'payment_reconciliation_evidence', 'payment_refund_approval',
            'payment_refund_execution', 'payment_refund_requested'
          )) THEN
          RAISE EXCEPTION 'Current Payment review authority is required' USING ERRCODE = '42501';
        END IF;

        SELECT payments.id INTO v_payment_id
          FROM public.payments AS payments
          JOIN public.orders AS orders ON orders.id = payments.order_id
          JOIN public.branches AS branches ON branches.id = orders.branch_id
          JOIN public.brands AS brands ON brands.id = branches.brand_id
         WHERE orders.id = p_order_id
           AND branches.id = p_branch_id
           AND brands.organization_id = p_organization_id;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Payment activity scope is invalid' USING ERRCODE = '42501';
        END IF;

        RETURN QUERY
        SELECT activity.activity_id, activity.activity_type, activity.occurred_at,
               activity.status, activity.method, activity.amount, activity.currency_code,
               activity.actor_id, activity.related_id, activity.failure_code
          FROM (
            SELECT attempts.id AS activity_id,
                   'payment_attempt'::varchar AS activity_type,
                   attempts.created_at AS occurred_at,
                   attempts.status, attempts.method,
                   COALESCE(attempts.confirmed_amount, attempts.requested_amount) AS amount,
                   attempts.currency_code,
                   attempts.confirmed_by_actor_id AS actor_id,
                   NULL::uuid AS related_id,
                   attempts.failure_code
              FROM public.payment_attempts AS attempts
             WHERE attempts.payment_id = v_payment_id
            UNION ALL
            SELECT evidence.id, 'payment_reconciliation_evidence'::varchar,
                   evidence.created_at, evidence.classification, evidence.source_type,
                   evidence.amount, evidence.currency_code, evidence.recorded_by_actor_id,
                   cases.id, NULL::varchar
              FROM public.payment_reconciliation_evidence AS evidence
              JOIN public.payment_reconciliation_cases AS cases
                ON cases.evidence_id = evidence.id
             WHERE evidence.payment_id = v_payment_id
            UNION ALL
            SELECT decisions.id, 'payment_reconciliation_decision'::varchar,
                   decisions.decided_at, decisions.decision, NULL::varchar,
                   NULL::bigint, NULL::varchar, decisions.actor_id,
                   decisions.payment_reconciliation_case_id, NULL::varchar
              FROM public.payment_reconciliation_decisions AS decisions
             WHERE decisions.payment_id = v_payment_id
            UNION ALL
            SELECT refunds.id, 'payment_refund_requested'::varchar,
                   refunds.requested_at, 'requested'::varchar, refunds.refund_method,
                   refunds.amount, refunds.currency_code, refunds.requested_by_actor_id,
                   refunds.id, NULL::varchar
              FROM public.payment_refunds AS refunds
             WHERE refunds.payment_id = v_payment_id
            UNION ALL
            SELECT approvals.id, 'payment_refund_approval'::varchar,
                   approvals.approved_at, 'approved'::varchar, refunds.refund_method,
                   refunds.amount, refunds.currency_code, approvals.actor_id,
                   refunds.id, NULL::varchar
              FROM public.payment_refund_approvals AS approvals
              JOIN public.payment_refunds AS refunds
                ON refunds.id = approvals.payment_refund_id
             WHERE approvals.payment_id = v_payment_id
            UNION ALL
            SELECT executions.id, 'payment_refund_execution'::varchar,
                   executions.executed_at, executions.outcome, executions.refund_method,
                   refunds.amount, refunds.currency_code, executions.actor_id,
                   refunds.id, executions.failure_code
              FROM public.payment_refund_execution_attempts AS executions
              JOIN public.payment_refunds AS refunds
                ON refunds.id = executions.payment_refund_id
             WHERE executions.payment_id = v_payment_id
          ) AS activity
         WHERE p_cursor_occurred_at IS NULL
            OR activity.occurred_at < p_cursor_occurred_at
            OR (activity.occurred_at = p_cursor_occurred_at
                AND activity.activity_type > p_cursor_activity_type)
            OR (activity.occurred_at = p_cursor_occurred_at
                AND activity.activity_type = p_cursor_activity_type
                AND activity.activity_id > p_cursor_id)
         ORDER BY activity.occurred_at DESC, activity.activity_type, activity.activity_id
         LIMIT p_limit;
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_list_activity(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid,
        timestamptz, uuid, timestamptz, varchar, uuid, integer
      ) FROM PUBLIC;
    SQL
  end
end
