class EnforceAuthorizedOrderCancellationProtocol < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"

    create_table :order_cancellation_transition_contexts, id: :uuid do |table|
      table.integer :backend_pid, null: false
      table.bigint :transaction_id, null: false
      table.string :operation_type, null: false, limit: 32
      table.string :capability, null: false, limit: 120
      table.string :authority_kind, null: false, limit: 32
      table.references :brand, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :order, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.uuid :order_cancellation_case_id
      table.uuid :actor_id, null: false
      table.uuid :session_id, null: false
      table.uuid :correlation_id, null: false
      table.uuid :membership_reference, null: false
      table.uuid :employee_reference
      table.uuid :assurance_reference, null: false
      table.string :reason, null: false, limit: 500
      table.string :idempotency_key, null: false, limit: 200
      table.string :order_status_snapshot, null: false, limit: 24
      table.timestamp :authorized_at, null: false
      table.timestamp :opened_at, null: false
      table.timestamp :completed_at
    end
    add_foreign_key :order_cancellation_transition_contexts, :operational_actor_references,
      column: :actor_id, primary_key: :id, on_delete: :restrict
    add_foreign_key :order_cancellation_transition_contexts, :order_cancellation_cases,
      column: :order_cancellation_case_id, on_delete: :restrict, deferrable: :deferred
    add_index :order_cancellation_transition_contexts,
      %i[backend_pid transaction_id order_id],
      name: "idx_order_cancellation_context_runtime"
    add_check_constraint :order_cancellation_transition_contexts,
      "operation_type IN ('cancel_request', 'cancel_approve')",
      name: "order_cancellation_context_operation"
    add_check_constraint :order_cancellation_transition_contexts,
      "capability = CASE operation_type WHEN 'cancel_request' THEN 'pos.orders.cancel' " \
        "ELSE 'pos.orders.cancel.approve' END",
      name: "order_cancellation_context_capability"
    add_check_constraint :order_cancellation_transition_contexts,
      "authority_kind IN ('permission_profile', 'brand_ownership')",
      name: "order_cancellation_context_authority"
    add_check_constraint :order_cancellation_transition_contexts,
      "employee_reference IS NULL AND assurance_reference = membership_reference",
      name: "order_cancellation_context_provenance"
    add_check_constraint :order_cancellation_transition_contexts,
      "length(btrim(reason)) BETWEEN 1 AND 500",
      name: "order_cancellation_context_reason"
    add_check_constraint :order_cancellation_transition_contexts,
      "length(idempotency_key) BETWEEN 16 AND 200 AND " \
        "idempotency_key COLLATE \"C\" ~ '^[!-~]+$'",
      name: "order_cancellation_context_key"

    execute <<~SQL
      CREATE FUNCTION public.order_cancellation_guarded_runtime()
      RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
        SELECT NOT (
          session_user = pg_get_userbyid(tables.relowner)
          OR pg_has_role(session_user, pg_get_userbyid(tables.relowner), 'MEMBER')
        )
        FROM pg_class AS tables
        WHERE tables.oid = 'public.orders'::regclass
      $function$;

      CREATE FUNCTION public.order_open_cancellation_transition(
        p_operation_type character varying,
        p_session_secret character varying,
        p_brand_id uuid,
        p_branch_id uuid,
        p_order_id uuid,
        p_actor_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_capability character varying,
        p_authority_kind character varying,
        p_membership_reference uuid,
        p_employee_reference uuid,
        p_assurance_reference uuid,
        p_authorized_at timestamp with time zone,
        p_reason character varying,
        p_idempotency_key character varying,
        p_case_id uuid
      ) RETURNS uuid
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      DECLARE
        v_context_id uuid := gen_random_uuid();
        v_order_status varchar;
        v_order_total bigint;
      BEGIN
        IF p_operation_type NOT IN ('cancel_request', 'cancel_approve')
           OR p_capability <> (CASE p_operation_type
             WHEN 'cancel_request' THEN 'pos.orders.cancel'
             ELSE 'pos.orders.cancel.approve'
           END)
           OR p_authority_kind NOT IN ('permission_profile', 'brand_ownership')
           OR p_correlation_id IS NULL
           OR p_employee_reference IS NOT NULL
           OR p_assurance_reference IS DISTINCT FROM p_membership_reference
           OR length(btrim(COALESCE(p_reason, ''))) NOT BETWEEN 1 AND 500
           OR length(COALESCE(p_idempotency_key, '')) NOT BETWEEN 16 AND 200
           OR p_idempotency_key COLLATE "C" !~ '^[!-~]+$'
           OR NOT public.access_control_business_authority_is_current(
             p_session_secret, p_actor_id, p_brand_id, p_branch_id, p_session_id,
             p_capability, p_authority_kind, p_membership_reference, p_authorized_at
           ) THEN
          RAISE EXCEPTION 'Order cancellation operation is not approved'
            USING ERRCODE = '42501';
        END IF;

        SELECT orders.status, orders.total_amount
          INTO STRICT v_order_status, v_order_total
          FROM public.orders AS orders
          JOIN public.branches AS branches
            ON branches.id = orders.branch_id AND branches.brand_id = p_brand_id
         WHERE orders.id = p_order_id AND orders.branch_id = p_branch_id
         FOR UPDATE OF orders;

        IF v_order_status NOT IN ('draft', 'confirmed', 'held', 'expired')
           OR (v_order_status = 'draft' AND v_order_total <= 0) THEN
          RAISE EXCEPTION 'Order is not eligible for direct cancellation'
            USING ERRCODE = '23514';
        END IF;

        PERFORM 1 FROM public.payments WHERE order_id = p_order_id FOR UPDATE;
        IF EXISTS (
          SELECT 1 FROM public.payments AS payments
           WHERE payments.order_id = p_order_id
             AND (payments.funding_status <> 'unpaid'
               OR payments.attempt_activity <> 'idle'
               OR payments.successful_amount <> 0
               OR payments.refunded_amount <> 0)
        ) OR EXISTS (
          SELECT 1 FROM public.payment_attempts AS attempts
          JOIN public.payments AS payments ON payments.id = attempts.payment_id
           WHERE payments.order_id = p_order_id
             AND attempts.status IN ('initiated', 'pending', 'unknown', 'succeeded')
        ) THEN
          RAISE EXCEPTION 'Order cancellation requires financial recovery'
            USING ERRCODE = '23514';
        END IF;

        PERFORM 1 FROM public.preparation_tickets WHERE order_id = p_order_id FOR UPDATE;
        IF FOUND THEN
          RAISE EXCEPTION 'Order cancellation requires Preparation recovery'
            USING ERRCODE = '23514';
        END IF;

        IF p_operation_type = 'cancel_request' THEN
          IF p_case_id IS NOT NULL OR EXISTS (
            SELECT 1 FROM public.order_cancellation_cases WHERE order_id = p_order_id
          ) THEN
            RAISE EXCEPTION 'Cancellation request scope is invalid' USING ERRCODE = '42501';
          END IF;
        ELSE
          PERFORM 1 FROM public.order_cancellation_cases
           WHERE id = p_case_id AND order_id = p_order_id
             AND brand_id = p_brand_id AND branch_id = p_branch_id
             AND status = 'awaiting_approval' AND reason = btrim(p_reason)
           FOR UPDATE;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Cancellation approval scope is invalid' USING ERRCODE = '42501';
          END IF;
        END IF;

        INSERT INTO public.order_cancellation_transition_contexts (
          id, backend_pid, transaction_id, operation_type, capability, authority_kind,
          brand_id, branch_id, order_id, order_cancellation_case_id, actor_id,
          session_id, correlation_id, membership_reference, employee_reference,
          assurance_reference, reason, idempotency_key, order_status_snapshot,
          authorized_at, opened_at
        ) VALUES (
          v_context_id, pg_backend_pid(), txid_current(), p_operation_type,
          p_capability, p_authority_kind, p_brand_id, p_branch_id, p_order_id,
          p_case_id, p_actor_id, p_session_id, p_correlation_id,
          p_membership_reference, p_employee_reference, p_assurance_reference,
          btrim(p_reason), p_idempotency_key, v_order_status, p_authorized_at,
          statement_timestamp()
        );
        RETURN v_context_id;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Order cancellation scope is required'
          USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.order_require_cancellation_transition()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      BEGIN
        IF NOT public.order_cancellation_guarded_runtime() THEN
          RETURN NEW;
        END IF;
        IF NEW.status = 'cancelled' AND OLD.status IS DISTINCT FROM NEW.status
           AND NOT EXISTS (
             SELECT 1 FROM public.order_cancellation_transition_contexts AS contexts
              WHERE contexts.backend_pid = pg_backend_pid()
                AND contexts.transaction_id = txid_current()
                AND contexts.order_id = NEW.id
                AND contexts.order_status_snapshot = OLD.status
                AND contexts.completed_at IS NULL
           ) THEN
          RAISE EXCEPTION 'Order cancellation requires an authorized cancellation protocol'
            USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE FUNCTION public.order_bind_cancellation_case()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      DECLARE
        v_context_id uuid;
      BEGIN
        IF NOT public.order_cancellation_guarded_runtime() THEN
          RETURN NEW;
        END IF;
        SELECT contexts.id INTO STRICT v_context_id
          FROM public.order_cancellation_transition_contexts AS contexts
         WHERE contexts.backend_pid = pg_backend_pid()
           AND contexts.transaction_id = txid_current()
           AND contexts.operation_type = 'cancel_request'
           AND contexts.order_id = NEW.order_id
           AND contexts.brand_id = NEW.brand_id
           AND contexts.branch_id = NEW.branch_id
           AND contexts.actor_id = NEW.requested_by_actor_id
           AND contexts.actor_id = NEW.executed_by_actor_id
           AND contexts.order_status_snapshot = NEW.order_status_snapshot
           AND contexts.reason = NEW.reason
           AND contexts.idempotency_key = NEW.request_idempotency_key
           AND contexts.completed_at IS NULL
           AND NEW.status = 'executed'
           AND NEW.payment_state_snapshot = 'unpaid'
           AND NEW.preparation_state_snapshot = 'none'
           AND NEW.refund_required_amount = 0;
        UPDATE public.order_cancellation_transition_contexts
           SET order_cancellation_case_id = NEW.id
         WHERE id = v_context_id AND order_cancellation_case_id IS NULL;
        IF NOT FOUND THEN
          RAISE no_data_found;
        END IF;
        RETURN NEW;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'Order cancellation evidence requires one exact authorized protocol'
          USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.order_guard_cancellation_case_execution()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      BEGIN
        IF NOT public.order_cancellation_guarded_runtime() THEN
          RETURN NEW;
        END IF;
        IF OLD.status = 'awaiting_approval' AND NEW.status = 'executed'
           AND NOT EXISTS (
             SELECT 1 FROM public.order_cancellation_transition_contexts AS contexts
              WHERE contexts.backend_pid = pg_backend_pid()
                AND contexts.transaction_id = txid_current()
                AND contexts.operation_type = 'cancel_approve'
                AND contexts.order_cancellation_case_id = NEW.id
                AND contexts.order_id = NEW.order_id
                AND contexts.brand_id = NEW.brand_id
                AND contexts.branch_id = NEW.branch_id
                AND contexts.actor_id = NEW.approved_by_actor_id
                AND contexts.actor_id = NEW.executed_by_actor_id
                AND contexts.reason = NEW.reason
                AND contexts.idempotency_key = NEW.approval_idempotency_key
                AND contexts.completed_at IS NULL
           ) THEN
          RAISE EXCEPTION 'Cancellation approval requires an authorized protocol'
            USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE FUNCTION public.order_guard_cancellation_event_insert()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      BEGIN
        IF NOT public.order_cancellation_guarded_runtime() THEN
          RETURN NEW;
        END IF;
        IF NEW.event_type IN (
          'cancellation_requested', 'cancellation_approved', 'cancellation_executed'
        ) AND NOT EXISTS (
          SELECT 1 FROM public.order_cancellation_transition_contexts AS contexts
           WHERE contexts.backend_pid = pg_backend_pid()
             AND contexts.transaction_id = txid_current()
             AND contexts.order_cancellation_case_id = NEW.order_cancellation_case_id
             AND contexts.brand_id = NEW.brand_id
             AND contexts.branch_id = NEW.branch_id
             AND contexts.actor_id = NEW.actor_id
             AND contexts.idempotency_key = NEW.idempotency_key
             AND contexts.order_id::text = NEW.metadata ->> 'order_id'
             AND contexts.operation_type = NEW.metadata ->> 'operation'
             AND contexts.capability = NEW.metadata ->> 'capability'
             AND contexts.correlation_id::text = NEW.metadata ->> 'correlation_id'
             AND contexts.authority_kind = NEW.metadata ->> 'authority_kind'
             AND contexts.membership_reference::text = NEW.metadata ->> 'membership_reference'
             AND NEW.metadata ->> 'employee_reference' = 'none'
             AND contexts.assurance_reference::text = NEW.metadata ->> 'assurance_reference'
             AND (
               (contexts.operation_type = 'cancel_request' AND
                NEW.event_type IN ('cancellation_requested', 'cancellation_executed'))
               OR
               (contexts.operation_type = 'cancel_approve' AND
                NEW.event_type IN ('cancellation_approved', 'cancellation_executed'))
             )
             AND contexts.completed_at IS NULL
        ) THEN
          RAISE EXCEPTION 'Cancellation audit event requires an authorized protocol'
            USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE FUNCTION public.order_complete_cancellation_transition(p_context_id uuid)
      RETURNS void
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      BEGIN
        UPDATE public.order_cancellation_transition_contexts AS contexts
           SET completed_at = statement_timestamp()
         WHERE contexts.id = p_context_id
           AND contexts.backend_pid = pg_backend_pid()
           AND contexts.transaction_id = txid_current()
           AND contexts.order_cancellation_case_id IS NOT NULL
           AND contexts.completed_at IS NULL
           AND EXISTS (
             SELECT 1 FROM public.orders AS orders
              WHERE orders.id = contexts.order_id
                AND orders.branch_id = contexts.branch_id
                AND orders.status = 'cancelled'
           )
           AND EXISTS (
             SELECT 1 FROM public.order_cancellation_cases AS cases
              WHERE cases.id = contexts.order_cancellation_case_id
                AND cases.order_id = contexts.order_id
                AND cases.brand_id = contexts.brand_id
                AND cases.branch_id = contexts.branch_id
                AND cases.reason = contexts.reason
                AND cases.status = 'executed'
                AND (
                  (contexts.operation_type = 'cancel_request'
                    AND cases.requested_by_actor_id = contexts.actor_id
                    AND cases.executed_by_actor_id = contexts.actor_id
                    AND cases.request_idempotency_key = contexts.idempotency_key)
                  OR
                  (contexts.operation_type = 'cancel_approve'
                    AND cases.approved_by_actor_id = contexts.actor_id
                    AND cases.executed_by_actor_id = contexts.actor_id
                    AND cases.approval_idempotency_key = contexts.idempotency_key)
                )
           )
           AND EXISTS (
             SELECT 1 FROM public.order_operational_case_events AS events
              WHERE events.order_cancellation_case_id = contexts.order_cancellation_case_id
                AND events.brand_id = contexts.brand_id
                AND events.branch_id = contexts.branch_id
                AND events.actor_id = contexts.actor_id
                AND events.idempotency_key = contexts.idempotency_key
                AND events.event_type = CASE contexts.operation_type
                  WHEN 'cancel_request' THEN 'cancellation_requested'
                  ELSE 'cancellation_approved'
                END
           )
           AND EXISTS (
             SELECT 1 FROM public.order_operational_case_events AS events
              WHERE events.order_cancellation_case_id = contexts.order_cancellation_case_id
                AND events.brand_id = contexts.brand_id
                AND events.branch_id = contexts.branch_id
                AND events.actor_id = contexts.actor_id
                AND events.idempotency_key = contexts.idempotency_key
                AND events.event_type = 'cancellation_executed'
           );
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Cancellation protocol completion is invalid' USING ERRCODE = '42501';
        END IF;
      END;
      $function$;

      CREATE FUNCTION public.require_order_cancellation_transition_completion()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      BEGIN
        IF EXISTS (
          SELECT 1 FROM public.order_cancellation_transition_contexts
           WHERE id = NEW.id AND completed_at IS NULL
        ) THEN
          RAISE EXCEPTION 'Order cancellation protocol was not completed'
            USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER orders_require_cancellation_protocol
        BEFORE UPDATE OF status ON public.orders
        FOR EACH ROW EXECUTE FUNCTION public.order_require_cancellation_transition();
      CREATE TRIGGER order_cancellation_cases_bind_protocol
        BEFORE INSERT ON public.order_cancellation_cases
        FOR EACH ROW EXECUTE FUNCTION public.order_bind_cancellation_case();
      CREATE TRIGGER order_cancellation_cases_guard_execution
        BEFORE UPDATE OF status ON public.order_cancellation_cases
        FOR EACH ROW EXECUTE FUNCTION public.order_guard_cancellation_case_execution();
      CREATE TRIGGER order_cancellation_events_guard_insert
        BEFORE INSERT ON public.order_operational_case_events
        FOR EACH ROW EXECUTE FUNCTION public.order_guard_cancellation_event_insert();
      CREATE CONSTRAINT TRIGGER order_cancellation_contexts_require_completion
        AFTER INSERT OR UPDATE ON public.order_cancellation_transition_contexts
        DEFERRABLE INITIALLY DEFERRED
        FOR EACH ROW EXECUTE FUNCTION public.require_order_cancellation_transition_completion();

      REVOKE ALL ON TABLE public.order_cancellation_transition_contexts FROM PUBLIC;
      REVOKE ALL ON FUNCTION
        public.order_cancellation_guarded_runtime(),
        public.order_open_cancellation_transition(
          character varying, character varying, uuid, uuid, uuid, uuid, uuid, uuid,
          character varying, character varying, uuid, uuid, uuid, timestamp with time zone,
          character varying, character varying, uuid
        ),
        public.order_require_cancellation_transition(),
        public.order_bind_cancellation_case(),
        public.order_guard_cancellation_case_execution(),
        public.order_guard_cancellation_event_insert(),
        public.order_complete_cancellation_transition(uuid),
        public.require_order_cancellation_transition_completion()
      FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Authorized cancellation protocol and retained evidence cannot be discarded"
  end
end
