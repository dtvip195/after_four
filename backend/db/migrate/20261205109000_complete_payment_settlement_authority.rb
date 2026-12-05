class CompletePaymentSettlementAuthority < ActiveRecord::Migration[8.1]
  LOCK_TIMEOUT = "5s"
  STATEMENT_TIMEOUT = "30s"

  def up
    execute "SET LOCAL lock_timeout = '#{LOCK_TIMEOUT}'"
    execute "SET LOCAL statement_timeout = '#{STATEMENT_TIMEOUT}'"
    execute <<~SQL
      LOCK TABLE public.audit_events, public.payments, public.payment_attempts,
        public.preparation_settlement_contexts IN SHARE ROW EXCLUSIVE MODE
    SQL

    create_transition_context!
    create_open_function!
    create_apply_function!
    replace_preparation_capture!
    create_completion_contract!
    create_order_target_function!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Payment settlement authority and provenance evidence must be retained"
  end

  private

  def create_transition_context!
    create_table :payment_settlement_transition_contexts, id: :uuid do |table|
      table.integer :backend_pid, null: false
      table.bigint :transaction_id, null: false
      table.uuid :organization_id, null: false
      table.uuid :branch_id, null: false
      table.uuid :order_id, null: false
      table.uuid :payment_id, null: false
      table.uuid :payment_attempt_id, null: false
      table.uuid :actor_id, null: false
      table.uuid :session_id, null: false
      table.uuid :correlation_id, null: false
      table.uuid :role_assignment_reference, null: false
      table.uuid :employee_reference
      table.uuid :assurance_reference
      table.string :capability, null: false
      table.string :authority_kind, null: false
      table.bigint :requested_amount, null: false
      table.string :currency_code, null: false
      table.string :idempotency_key, null: false
      table.string :expected_attempt_status, null: false
      table.string :producer, null: false, default: "payments.confirm_settlement"
      table.uuid :audit_event_id
      table.datetime :authorized_at, null: false
      table.datetime :decided_at, null: false
      table.datetime :applied_at
      table.datetime :completed_at
      table.timestamps null: false
    end
    add_index :payment_settlement_transition_contexts,
      [ :backend_pid, :transaction_id, :payment_id ],
      unique: true,
      name: "uq_payment_settlement_transition_current"
    add_index :payment_settlement_transition_contexts, :payment_attempt_id,
      unique: true,
      name: "uq_payment_settlement_transition_attempt"
    add_check_constraint :payment_settlement_transition_contexts,
      "backend_pid > 0 AND transaction_id > 0",
      name: "payment_settlement_transition_backend_valid"
    add_check_constraint :payment_settlement_transition_contexts,
      "capability = 'pos.payments.cash.confirm' " \
        "AND authority_kind IN ('owner', 'branch_manager', 'staff') " \
        "AND expected_attempt_status IN ('succeeded', 'failed') " \
        "AND producer = 'payments.confirm_settlement'",
      name: "payment_settlement_transition_authority_valid"
    add_check_constraint :payment_settlement_transition_contexts,
      "completed_at IS NULL OR applied_at IS NOT NULL",
      name: "payment_settlement_transition_completion_shape"
    add_foreign_key :payment_settlement_transition_contexts, :orders,
      column: :order_id, on_delete: :restrict
    add_foreign_key :payment_settlement_transition_contexts, :payments,
      column: :payment_id, on_delete: :restrict
    add_foreign_key :payment_settlement_transition_contexts, :audit_events,
      column: :audit_event_id, on_delete: :restrict
    add_column :preparation_settlement_contexts, :payment_transition_context_id, :uuid
    add_foreign_key :preparation_settlement_contexts, :payment_settlement_transition_contexts,
      column: :payment_transition_context_id,
      name: "fk_preparation_settlement_payment_transition",
      on_delete: :restrict
    execute <<~SQL
      REVOKE ALL ON TABLE public.payment_settlement_transition_contexts FROM PUBLIC;
    SQL
  end

  def create_open_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_open_settlement_transition(
        p_session_secret varchar, p_order_id uuid, p_payment_id uuid,
        p_requested_amount bigint, p_currency_code varchar, p_idempotency_key varchar,
        p_attempt_id uuid, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid,
        p_session_id uuid, p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_correlation_id uuid, p_authorized_at timestamptz
      ) RETURNS TABLE(context_id uuid, decided_at timestamptz, replayed boolean)
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context_id uuid := gen_random_uuid();
        v_now timestamptz := clock_timestamp();
        v_role public.role_assignments%ROWTYPE;
        v_payment public.payments%ROWTYPE;
        v_existing public.payment_attempts%ROWTYPE;
      BEGIN
        IF p_capability <> 'pos.payments.cash.confirm'
           OR p_authority_kind NOT IN ('owner', 'branch_manager', 'staff')
           OR p_correlation_id IS NULL
           OR p_idempotency_key IS NULL OR p_idempotency_key = ''
           OR p_requested_amount < 0 THEN
          RAISE EXCEPTION 'Cash settlement operation is not approved' USING ERRCODE = '42501';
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
          RAISE EXCEPTION 'Verified live Session is required for cash settlement'
            USING ERRCODE = '42501';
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
          RAISE EXCEPTION 'Effective scoped Payment role is required' USING ERRCODE = '42501';
        END IF;

        IF p_authority_kind IN ('owner', 'branch_manager') THEN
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
            RAISE EXCEPTION 'Exact active MFA assurance is required for cash settlement'
              USING ERRCODE = '42501';
          END IF;
        ELSIF p_assurance_reference IS NOT NULL THEN
          RAISE EXCEPTION 'Staff settlement must not invent MFA provenance' USING ERRCODE = '42501';
        END IF;

        IF p_authority_kind = 'owner' THEN
          IF p_employee_reference IS NOT NULL THEN
            RAISE EXCEPTION 'Owner settlement must not invent Workforce provenance'
              USING ERRCODE = '42501';
          END IF;
        ELSE
          PERFORM 1
            FROM public.user_employee_links AS links
            JOIN public.employees AS employees
              ON employees.id = links.employee_id
             AND employees.organization_id = links.organization_id
           WHERE links.user_id = p_actor_id
             AND links.employee_id = p_employee_reference
             AND links.organization_id = p_organization_id
             AND links.effective_from <= v_now
             AND (links.effective_until IS NULL OR links.effective_until > v_now)
             AND (links.terminated_at IS NULL OR links.terminated_at > v_now)
           FOR SHARE OF links, employees;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Effective Workforce scope is required for cash settlement'
              USING ERRCODE = '42501';
          END IF;
          PERFORM 1 FROM public.employee_branch_assignments AS assignments
           WHERE assignments.employee_id = p_employee_reference
             AND assignments.organization_id = p_organization_id
             AND assignments.branch_id = p_branch_id
             AND assignments.effective_from <= v_now
             AND (assignments.effective_until IS NULL OR assignments.effective_until > v_now)
             AND (assignments.terminated_at IS NULL OR assignments.terminated_at > v_now)
           FOR SHARE;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Effective Workforce scope is required for cash settlement'
              USING ERRCODE = '42501';
          END IF;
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
        SELECT * INTO v_existing FROM public.payment_attempts AS attempts
         WHERE attempts.payment_id = p_payment_id
           AND attempts.idempotency_key = p_idempotency_key
         FOR SHARE;
        IF FOUND THEN
          IF v_existing.method <> 'cash'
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
          authorized_at, decided_at, created_at, updated_at
        ) VALUES (
          v_context_id, pg_backend_pid(), txid_current(), p_organization_id, p_branch_id,
          p_order_id, p_payment_id, p_attempt_id, p_actor_id, p_session_id,
          p_role_assignment_reference, p_employee_reference, p_assurance_reference,
          p_correlation_id, p_capability, p_authority_kind, p_requested_amount,
          upper(p_currency_code),
          p_idempotency_key,
          CASE WHEN p_requested_amount = v_payment.target_amount
                 AND upper(p_currency_code) = v_payment.currency_code
               THEN 'succeeded' ELSE 'failed' END,
          p_authorized_at, v_now, v_now, v_now
        );
        RETURN QUERY SELECT v_context_id, v_now, false;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact settlement authorization context is required'
          USING ERRCODE = '42501';
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_open_settlement_transition(
        varchar, uuid, uuid, bigint, varchar, varchar, uuid, uuid, uuid, uuid,
        uuid, varchar, varchar, uuid, uuid, uuid, uuid, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def create_apply_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_apply_settlement_transition(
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
           OR p_method <> 'cash'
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
             p_failure_code <> 'amount_mismatch' OR p_funding_status <> 'unpaid'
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
      REVOKE ALL ON FUNCTION public.payment_apply_settlement_transition(
        uuid, uuid, varchar, varchar, bigint, bigint, varchar, varchar, uuid,
        timestamptz, varchar, varchar, bigint, bigint, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def replace_preparation_capture!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.capture_preparation_settlement_context()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_order public.orders%ROWTYPE;
        v_transition public.payment_settlement_transition_contexts%ROWTYPE;
        v_owner name;
        v_organization_id uuid;
        v_attempt_id uuid;
      BEGIN
        IF OLD.funding_status = 'fully_paid' OR NEW.funding_status <> 'fully_paid' THEN
          RETURN NEW;
        END IF;
        IF NEW.attempt_activity <> 'idle'
           OR NEW.successful_amount IS DISTINCT FROM NEW.target_amount
           OR NEW.fully_settled_at IS NULL THEN
          RAISE EXCEPTION 'Exact successful Payment settlement evidence is required'
            USING ERRCODE = '42501';
        END IF;

        SELECT pg_get_userbyid(relations.relowner) INTO STRICT v_owner
          FROM pg_class AS relations WHERE relations.oid = 'public.payments'::regclass;
        IF session_user = v_owner OR pg_has_role(session_user, v_owner, 'MEMBER') THEN
          SELECT * INTO STRICT v_order FROM public.orders AS orders
           WHERE orders.id = NEW.order_id FOR SHARE;
          IF v_order.status <> 'confirmed'
             OR v_order.payment_expires_at IS NULL
             OR NEW.fully_settled_at >= v_order.payment_expires_at THEN
            RETURN NEW;
          END IF;
          SELECT brands.organization_id INTO STRICT v_organization_id
            FROM public.branches AS branches
            JOIN public.brands AS brands ON brands.id = branches.brand_id
           WHERE branches.id = v_order.branch_id FOR SHARE OF branches, brands;
          SELECT attempts.id INTO STRICT v_attempt_id
            FROM public.payment_attempts AS attempts
           WHERE attempts.payment_id = NEW.id
             AND attempts.status = 'succeeded'
             AND attempts.requested_amount = NEW.target_amount
             AND attempts.confirmed_amount = NEW.target_amount
             AND attempts.currency_code = NEW.currency_code
             AND attempts.confirmed_at = NEW.fully_settled_at;
          INSERT INTO public.preparation_settlement_contexts (
            id, backend_pid, transaction_id, organization_id, branch_id, order_id,
            payment_id, payment_attempt_id, settled_at, opened_at
          ) VALUES (
            gen_random_uuid(), pg_backend_pid(), txid_current(), v_organization_id,
            v_order.branch_id, v_order.id, NEW.id, v_attempt_id,
            NEW.fully_settled_at, clock_timestamp()
          );
          RETURN NEW;
        END IF;

        SELECT * INTO STRICT v_transition
          FROM public.payment_settlement_transition_contexts AS contexts
         WHERE contexts.backend_pid = pg_backend_pid()
           AND contexts.transaction_id = txid_current()
           AND contexts.payment_id = NEW.id
           AND contexts.payment_attempt_id IN (
             SELECT attempts.id FROM public.payment_attempts AS attempts
              WHERE attempts.payment_id = NEW.id
                AND attempts.status = 'succeeded'
                AND attempts.confirmed_at = NEW.fully_settled_at
           )
           AND contexts.expected_attempt_status = 'succeeded'
           AND contexts.applied_at IS NOT NULL
           AND contexts.completed_at IS NULL
         FOR SHARE;
        SELECT * INTO STRICT v_order FROM public.orders AS orders
         WHERE orders.id = NEW.order_id FOR SHARE;
        IF v_order.status <> 'confirmed'
           OR v_order.payment_expires_at IS NULL
           OR NEW.fully_settled_at >= v_order.payment_expires_at THEN
          RETURN NEW;
        END IF;
        INSERT INTO public.preparation_settlement_contexts (
          id, backend_pid, transaction_id, organization_id, branch_id, order_id,
          payment_id, payment_attempt_id, payment_transition_context_id,
          settled_at, opened_at
        ) VALUES (
          gen_random_uuid(), pg_backend_pid(), txid_current(), v_transition.organization_id,
          v_transition.branch_id, v_order.id, NEW.id, v_transition.payment_attempt_id,
          v_transition.id, NEW.fully_settled_at, clock_timestamp()
        );
        RETURN NEW;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'Verified successful Payment transition is required for Preparation'
          USING ERRCODE = '42501';
      END;
      $function$;
    SQL
  end

  def create_completion_contract!
    execute <<~SQL
      CREATE FUNCTION public.payment_complete_settlement_transition(
        p_context_id uuid, p_audit_event_id uuid
      )
      RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context public.payment_settlement_transition_contexts%ROWTYPE;
        v_audit public.audit_events%ROWTYPE;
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
               OR NOT (
                 v_audit.metadata @> jsonb_build_object(
                   'received_amount', v_context.requested_amount
                 )
               )
             )
           )
           OR (
             v_context.expected_attempt_status = 'succeeded' AND NOT (
               v_audit.metadata @> jsonb_build_object(
                 'amount', v_context.requested_amount
               ) AND (
                 v_audit.event_type = 'payment.confirmed'
                 AND EXISTS (
                   SELECT 1 FROM public.preparation_dispatches AS dispatches
                    WHERE dispatches.id = (v_audit.metadata->>'preparation_dispatch_id')::uuid
                      AND dispatches.order_id = v_context.order_id
                      AND dispatches.payment_id = v_context.payment_id
                 )
               ) OR v_audit.metadata @> jsonb_build_object(
                 'amount', v_context.requested_amount
               ) AND (
                 v_audit.event_type = 'payment.late_success_recorded'
                 AND EXISTS (
                   SELECT 1 FROM public.payment_review_cases AS reviews
                    WHERE reviews.id = (v_audit.metadata->>'review_case_id')::uuid
                      AND reviews.order_id = v_context.order_id
                      AND reviews.payment_id = v_context.payment_id
                      AND reviews.payment_attempt_id = v_context.payment_attempt_id
                 )
               )
             )
           ) THEN
          RAISE EXCEPTION 'Exact Payment audit provenance is required'
            USING ERRCODE = '42501';
        END IF;
        UPDATE public.payment_settlement_transition_contexts
           SET audit_event_id = p_audit_event_id,
               completed_at = clock_timestamp(), updated_at = clock_timestamp()
         WHERE id = p_context_id
           AND audit_event_id IS NULL;
        RETURN true;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'Applied current settlement transition and exact Audit are required'
          USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.require_payment_settlement_transition_completion()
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
        )
           OR NOT EXISTS (
             SELECT 1 FROM public.payment_attempts AS attempts
              WHERE attempts.id = NEW.payment_attempt_id
                AND attempts.payment_id = NEW.payment_id
                AND attempts.idempotency_key = NEW.idempotency_key
                AND attempts.status = NEW.expected_attempt_status
           ) THEN
          RAISE EXCEPTION 'Settlement transition must persist and complete atomically'
            USING ERRCODE = '23514';
        END IF;
        RETURN NULL;
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_complete_settlement_transition(uuid, uuid) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.require_payment_settlement_transition_completion() FROM PUBLIC;
      CREATE CONSTRAINT TRIGGER payment_settlement_transition_completion
        AFTER INSERT OR UPDATE ON public.payment_settlement_transition_contexts
        DEFERRABLE INITIALLY DEFERRED
        FOR EACH ROW EXECUTE FUNCTION public.require_payment_settlement_transition_completion();
    SQL
  end

  def create_order_target_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_create_order_target(
        p_order_id uuid, p_amount bigint, p_currency_code varchar, p_now timestamptz
      ) RETURNS uuid
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_payment public.payments%ROWTYPE;
        v_payment_id uuid := gen_random_uuid();
      BEGIN
        PERFORM 1 FROM public.order_commercial_transition_contexts AS contexts
         WHERE contexts.backend_pid = pg_backend_pid()
           AND contexts.transaction_id = txid_current()
           AND contexts.operation_type = 'confirm'
           AND contexts.order_id = p_order_id
           AND contexts.completed_at IS NULL
           AND contexts.authorization_locked;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Current Order confirmation authority is required'
            USING ERRCODE = '42501';
        END IF;
        SELECT * INTO v_payment FROM public.payments AS payments
         WHERE payments.order_id = p_order_id FOR UPDATE;
        IF FOUND THEN
          IF v_payment.target_amount IS DISTINCT FROM p_amount
             OR v_payment.currency_code IS DISTINCT FROM upper(p_currency_code)
             OR v_payment.funding_status <> 'unpaid'
             OR v_payment.attempt_activity <> 'idle'
             OR v_payment.successful_amount <> 0
             OR v_payment.refunded_amount <> 0
             OR EXISTS (SELECT 1 FROM public.payment_attempts WHERE payment_id = v_payment.id) THEN
            RAISE EXCEPTION 'Existing Payment is not an exact unused Order target'
              USING ERRCODE = '23514';
          END IF;
          RETURN v_payment.id;
        END IF;
        INSERT INTO public.payments (
          id, order_id, funding_status, attempt_activity, target_amount,
          successful_amount, refunded_amount, currency_code, lock_version,
          created_at, updated_at
        ) VALUES (
          v_payment_id, p_order_id, 'unpaid', 'idle', p_amount, 0, 0,
          upper(p_currency_code), 0, p_now, p_now
        );
        RETURN v_payment_id;
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_create_order_target(uuid, bigint, varchar, timestamptz)
        FROM PUBLIC;
    SQL
  end
end
