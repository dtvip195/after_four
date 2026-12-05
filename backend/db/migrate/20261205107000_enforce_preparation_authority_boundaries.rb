class EnforcePreparationAuthorityBoundaries < ActiveRecord::Migration[8.1]
  LOCK_TIMEOUT = "5s"
  STATEMENT_TIMEOUT = "5min"

  def up
    execute "SET LOCAL lock_timeout = '#{LOCK_TIMEOUT}'"
    execute "SET LOCAL statement_timeout = '#{STATEMENT_TIMEOUT}'"
    execute <<~SQL
      LOCK TABLE
        public.outbox_events,
        public.preparation_dispatches,
        public.orders,
        public.payments,
        public.payment_attempts,
        public.preparation_dispatch_attempts,
        public.preparation_dispatch_quarantines
      IN SHARE ROW EXCLUSIVE MODE
    SQL
    verify_historical_handoffs!

    create_settlement_context!
    create_settlement_capture!
    create_settlement_handoff!
    create_settlement_insert_guards!
    replace_worker_authority_functions!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "settlement provenance and worker authority evidence must be retained"
  end

  private

  def verify_historical_handoffs!
    incompatible = select_value(<<~SQL).to_i
      SELECT count(*)
        FROM public.preparation_dispatches AS dispatches
        LEFT JOIN public.orders AS orders ON orders.id = dispatches.order_id
        LEFT JOIN public.payments AS payments ON payments.id = dispatches.payment_id
        LEFT JOIN LATERAL (
          SELECT count(*) AS event_count,
                 count(*) FILTER (
                   WHERE events.event_key =
                           'preparation.dispatch_requested:' || dispatches.id::text
                     AND events.payload = jsonb_build_object(
                       'order_id', dispatches.order_id::text,
                       'payment_id', dispatches.payment_id::text,
                       'branch_id', dispatches.branch_id::text
                     )
                 ) AS matching_event_count
            FROM public.outbox_events AS events
           WHERE events.event_type = 'preparation.dispatch_requested'
             AND events.aggregate_type = 'PreparationDispatch'
             AND events.aggregate_id = dispatches.id
        ) AS matching_events ON TRUE
       WHERE orders.id IS NULL
          OR payments.id IS NULL
          OR payments.order_id IS DISTINCT FROM dispatches.order_id
          OR orders.branch_id IS DISTINCT FROM dispatches.branch_id
          OR payments.funding_status <> 'fully_paid'
          OR payments.attempt_activity <> 'idle'
          OR payments.successful_amount IS DISTINCT FROM payments.target_amount
          OR payments.fully_settled_at IS NULL
          OR NOT EXISTS (
            SELECT 1
              FROM public.payment_attempts AS attempts
             WHERE attempts.payment_id = payments.id
               AND attempts.status = 'succeeded'
               AND attempts.requested_amount = payments.target_amount
               AND attempts.confirmed_amount = payments.target_amount
               AND attempts.currency_code = payments.currency_code
               AND attempts.confirmed_at = payments.fully_settled_at
          )
          OR matching_events.event_count <> 1
          OR matching_events.matching_event_count <> 1
    SQL
    return if incompatible.zero?

    raise ActiveRecord::MigrationError,
      "Preparation authority preflight found #{incompatible} incompatible historical handoff(s); " \
        "preserve and reconcile settlement evidence before retrying migration 20261205107000"
  end

  def create_settlement_context!
    create_table :preparation_settlement_contexts, id: :uuid do |table|
      table.integer :backend_pid, null: false
      table.bigint :transaction_id, null: false
      table.uuid :organization_id, null: false
      table.uuid :branch_id, null: false
      table.uuid :order_id, null: false
      table.uuid :payment_id, null: false
      table.uuid :payment_attempt_id, null: false
      table.uuid :preparation_dispatch_id
      table.uuid :outbox_event_id
      table.datetime :settled_at, null: false
      table.datetime :opened_at, null: false
      table.datetime :completed_at
    end

    add_index :preparation_settlement_contexts, :payment_id,
      unique: true,
      name: "uq_preparation_settlement_contexts_payment"
    add_index :preparation_settlement_contexts,
      [ :backend_pid, :transaction_id, :payment_id ],
      unique: true,
      name: "uq_preparation_settlement_contexts_backend_transaction"
    add_check_constraint :preparation_settlement_contexts,
      "backend_pid > 0 AND transaction_id > 0",
      name: "preparation_settlement_contexts_backend_valid"
    add_check_constraint :preparation_settlement_contexts,
      "isfinite(settled_at) AND isfinite(opened_at) " \
        "AND (completed_at IS NULL OR isfinite(completed_at))",
      name: "preparation_settlement_contexts_times_finite"
    add_check_constraint :preparation_settlement_contexts,
      "(preparation_dispatch_id IS NULL) = (outbox_event_id IS NULL) " \
        "AND (completed_at IS NULL OR preparation_dispatch_id IS NOT NULL)",
      name: "preparation_settlement_contexts_completion_shape"

    add_foreign_key :preparation_settlement_contexts, :organizations,
      column: :organization_id,
      on_delete: :restrict
    add_foreign_key :preparation_settlement_contexts, :branches,
      column: :branch_id,
      on_delete: :restrict
    add_foreign_key :preparation_settlement_contexts, :orders,
      column: :order_id,
      on_delete: :restrict
    add_foreign_key :preparation_settlement_contexts, :payments,
      column: :payment_id,
      on_delete: :restrict
    add_foreign_key :preparation_settlement_contexts, :payment_attempts,
      column: :payment_attempt_id,
      on_delete: :restrict
    execute <<~SQL
      ALTER TABLE public.preparation_settlement_contexts
        ADD CONSTRAINT fk_preparation_settlement_contexts_dispatch
        FOREIGN KEY (preparation_dispatch_id)
        REFERENCES public.preparation_dispatches(id)
        ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED;
      ALTER TABLE public.preparation_settlement_contexts
        ADD CONSTRAINT fk_preparation_settlement_contexts_outbox
        FOREIGN KEY (outbox_event_id)
        REFERENCES public.outbox_events(id)
        ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED;
      REVOKE ALL ON TABLE public.preparation_settlement_contexts FROM PUBLIC;
    SQL
  end

  def create_settlement_capture!
    execute <<~SQL
      CREATE FUNCTION public.capture_preparation_settlement_context()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_order public.orders%ROWTYPE;
        v_organization_id uuid;
        v_attempt_id uuid;
      BEGIN
        IF OLD.funding_status = 'fully_paid' OR NEW.funding_status <> 'fully_paid' THEN
          RETURN NEW;
        END IF;

        IF NEW.attempt_activity <> 'idle'
           OR NEW.successful_amount IS DISTINCT FROM NEW.target_amount
           OR NEW.fully_settled_at IS NULL
           OR NOT isfinite(NEW.fully_settled_at) THEN
          RAISE EXCEPTION 'Exact successful Payment settlement evidence is required'
            USING ERRCODE = '42501';
        END IF;

        SELECT orders.* INTO STRICT v_order
          FROM public.orders AS orders
         WHERE orders.id = NEW.order_id
         FOR SHARE;
        IF v_order.status <> 'confirmed'
           OR v_order.payment_expires_at IS NULL
           OR NEW.fully_settled_at >= v_order.payment_expires_at THEN
          RETURN NEW;
        END IF;

        SELECT organizations.id INTO STRICT v_organization_id
          FROM public.branches AS branches
          JOIN public.brands AS brands ON brands.id = branches.brand_id
          JOIN public.organizations AS organizations ON organizations.id = brands.organization_id
         WHERE branches.id = v_order.branch_id
         FOR SHARE OF branches, brands, organizations;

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
          public.gen_random_uuid(), pg_backend_pid(), txid_current(), v_organization_id,
          v_order.branch_id, v_order.id, NEW.id, v_attempt_id,
          NEW.fully_settled_at, statement_timestamp()
        );
        RETURN NEW;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact successful Payment Attempt is required for Preparation'
          USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.capture_preparation_settlement_context() FROM PUBLIC;
      CREATE TRIGGER payments_capture_preparation_settlement
      AFTER UPDATE OF funding_status, attempt_activity, successful_amount, fully_settled_at
      ON public.payments
      FOR EACH ROW EXECUTE FUNCTION public.capture_preparation_settlement_context();
    SQL
  end

  def create_settlement_handoff!
    execute <<~SQL
      CREATE FUNCTION public.preparation_create_settlement_handoff(p_dispatch_id uuid)
      RETURNS uuid
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context public.preparation_settlement_contexts%ROWTYPE;
        v_existing public.preparation_dispatches%ROWTYPE;
        v_outbox_event_id uuid;
      BEGIN
        IF p_dispatch_id IS NULL THEN
          RAISE EXCEPTION 'Preparation Dispatch identity is required' USING ERRCODE = '22023';
        END IF;

        SELECT * INTO STRICT v_context
          FROM public.preparation_settlement_contexts AS contexts
         WHERE contexts.backend_pid = pg_backend_pid()
           AND contexts.transaction_id = txid_current()
           AND contexts.completed_at IS NULL
         FOR UPDATE;

        SELECT * INTO v_existing
          FROM public.preparation_dispatches AS dispatches
         WHERE dispatches.order_id = v_context.order_id
         FOR UPDATE;
        IF FOUND THEN
          IF v_existing.payment_id IS DISTINCT FROM v_context.payment_id
             OR v_existing.branch_id IS DISTINCT FROM v_context.branch_id
             OR v_existing.idempotency_key IS DISTINCT FROM
                'payment-settlement:' || v_context.payment_id::text
             OR NOT EXISTS (
               SELECT 1 FROM public.outbox_events AS events
                WHERE events.event_type = 'preparation.dispatch_requested'
                  AND events.aggregate_type = 'PreparationDispatch'
                  AND events.aggregate_id = v_existing.id
                  AND events.event_key = 'preparation.dispatch_requested:' || v_existing.id::text
                  AND events.payload = jsonb_build_object(
                    'order_id', v_context.order_id::text,
                    'payment_id', v_context.payment_id::text,
                    'branch_id', v_context.branch_id::text
                  )
             ) THEN
            RAISE EXCEPTION 'Existing Preparation settlement handoff is inconsistent'
              USING ERRCODE = '23514';
          END IF;
          RETURN v_existing.id;
        END IF;

        v_outbox_event_id := public.gen_random_uuid();
        UPDATE public.preparation_settlement_contexts
           SET preparation_dispatch_id = p_dispatch_id,
               outbox_event_id = v_outbox_event_id
         WHERE id = v_context.id;

        INSERT INTO public.preparation_dispatches (
          id, order_id, payment_id, branch_id, status, idempotency_key,
          requested_at, lock_version, created_at, updated_at
        ) VALUES (
          p_dispatch_id, v_context.order_id, v_context.payment_id, v_context.branch_id,
          'pending', 'payment-settlement:' || v_context.payment_id::text,
          v_context.settled_at, 0, v_context.settled_at, v_context.settled_at
        );
        INSERT INTO public.outbox_events (
          id, event_key, event_type, aggregate_type, aggregate_id, payload,
          status, delivery_attempts, occurred_at, available_at, created_at, updated_at
        ) VALUES (
          v_outbox_event_id, 'preparation.dispatch_requested:' || p_dispatch_id::text,
          'preparation.dispatch_requested', 'PreparationDispatch', p_dispatch_id,
          jsonb_build_object(
            'order_id', v_context.order_id::text,
            'payment_id', v_context.payment_id::text,
            'branch_id', v_context.branch_id::text
          ),
          'pending', 0, v_context.settled_at, v_context.settled_at,
          v_context.settled_at, v_context.settled_at
        );
        UPDATE public.preparation_settlement_contexts
           SET completed_at = statement_timestamp()
         WHERE id = v_context.id;
        RETURN p_dispatch_id;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact current-transaction settlement context is required'
          USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.preparation_create_settlement_handoff(uuid) FROM PUBLIC;
    SQL
  end

  def create_settlement_insert_guards!
    execute <<~SQL
      CREATE FUNCTION public.guard_preparation_settlement_handoff_insert()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_owner name;
        v_context public.preparation_settlement_contexts%ROWTYPE;
      BEGIN
        SELECT roles.rolname INTO STRICT v_owner
          FROM pg_class AS relations
          JOIN pg_roles AS roles ON roles.oid = relations.relowner
         WHERE relations.oid = TG_RELID;
        IF session_user = v_owner OR pg_has_role(session_user, v_owner, 'MEMBER') THEN
          RETURN NEW;
        END IF;
        IF TG_TABLE_NAME = 'outbox_events' THEN
          IF NEW.event_type <> 'preparation.dispatch_requested' THEN
            RETURN NEW;
          END IF;
        END IF;

        SELECT * INTO STRICT v_context
          FROM public.preparation_settlement_contexts AS contexts
         WHERE contexts.backend_pid = pg_backend_pid()
           AND contexts.transaction_id = txid_current()
           AND contexts.completed_at IS NULL;

        IF TG_TABLE_NAME = 'preparation_dispatches' THEN
          IF NEW.id IS DISTINCT FROM v_context.preparation_dispatch_id
             OR NEW.order_id IS DISTINCT FROM v_context.order_id
             OR NEW.payment_id IS DISTINCT FROM v_context.payment_id
             OR NEW.branch_id IS DISTINCT FROM v_context.branch_id
             OR NEW.status <> 'pending'
             OR NEW.idempotency_key IS DISTINCT FROM
                'payment-settlement:' || v_context.payment_id::text
             OR NEW.requested_at IS DISTINCT FROM v_context.settled_at THEN
            RAISE EXCEPTION 'Preparation Dispatch insert lacks exact settlement provenance'
              USING ERRCODE = '42501';
          END IF;
        ELSIF TG_TABLE_NAME = 'outbox_events' THEN
          IF NEW.id IS DISTINCT FROM v_context.outbox_event_id
             OR NEW.event_key IS DISTINCT FROM
                'preparation.dispatch_requested:' || v_context.preparation_dispatch_id::text
             OR NEW.aggregate_type <> 'PreparationDispatch'
             OR NEW.aggregate_id IS DISTINCT FROM v_context.preparation_dispatch_id
             OR NEW.payload IS DISTINCT FROM jsonb_build_object(
               'order_id', v_context.order_id::text,
               'payment_id', v_context.payment_id::text,
               'branch_id', v_context.branch_id::text
             )
             OR NEW.status <> 'pending'
             OR NEW.delivery_attempts <> 0
             OR NEW.occurred_at IS DISTINCT FROM v_context.settled_at
             OR NEW.available_at IS DISTINCT FROM v_context.settled_at THEN
            RAISE EXCEPTION 'Preparation Outbox insert lacks exact settlement provenance'
              USING ERRCODE = '42501';
          END IF;
        ELSE
          RAISE EXCEPTION 'Unsupported Preparation settlement relation' USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact current-transaction settlement context is required'
          USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.require_preparation_settlement_completion()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NOT EXISTS (
          SELECT 1
            FROM public.preparation_settlement_contexts AS contexts
            JOIN public.preparation_dispatches AS dispatches
              ON dispatches.id = contexts.preparation_dispatch_id
            JOIN public.outbox_events AS events
              ON events.id = contexts.outbox_event_id
           WHERE contexts.id = NEW.id
             AND contexts.completed_at IS NOT NULL
             AND dispatches.order_id = contexts.order_id
             AND dispatches.payment_id = contexts.payment_id
             AND dispatches.branch_id = contexts.branch_id
             AND events.aggregate_id = dispatches.id
             AND events.event_type = 'preparation.dispatch_requested'
        ) THEN
          RAISE EXCEPTION 'Settlement-created Preparation handoff must complete atomically'
            USING ERRCODE = '23514';
        END IF;
        RETURN NULL;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.guard_preparation_settlement_handoff_insert() FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.require_preparation_settlement_completion() FROM PUBLIC;
      CREATE TRIGGER preparation_dispatches_settlement_insert_guard
      BEFORE INSERT ON public.preparation_dispatches
      FOR EACH ROW EXECUTE FUNCTION public.guard_preparation_settlement_handoff_insert();
      CREATE TRIGGER preparation_outbox_settlement_insert_guard
      BEFORE INSERT ON public.outbox_events
      FOR EACH ROW WHEN (NEW.event_type = 'preparation.dispatch_requested')
      EXECUTE FUNCTION public.guard_preparation_settlement_handoff_insert();
      CREATE CONSTRAINT TRIGGER preparation_settlement_contexts_require_completion
      AFTER INSERT OR UPDATE ON public.preparation_settlement_contexts
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.require_preparation_settlement_completion();
    SQL
  end

  def replace_worker_authority_functions!
    execute <<~SQL
      DROP FUNCTION IF EXISTS public.preparation_claim_dispatch_delivery(
        uuid, uuid, uuid, varchar, timestamptz, integer, timestamptz
      );
      DROP FUNCTION IF EXISTS public.preparation_heartbeat_dispatch_delivery(
        uuid, uuid, timestamptz, timestamptz
      );
      DROP FUNCTION IF EXISTS public.preparation_succeed_dispatch_delivery(uuid, uuid, timestamptz);
      DROP FUNCTION IF EXISTS public.preparation_fail_dispatch_delivery(
        uuid, uuid, varchar, varchar, uuid, timestamptz, timestamptz
      );
      DROP FUNCTION IF EXISTS public.preparation_quarantine_dispatch_event(
        uuid, varchar, uuid, uuid, timestamptz
      );

      CREATE FUNCTION public.preparation_claim_dispatch_delivery(
        p_outbox_event_id uuid,
        p_system_invocation_id uuid,
        p_lease_token uuid,
        p_lease_owner varchar
      ) RETURNS uuid
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_event public.outbox_events%ROWTYPE;
        v_latest public.preparation_dispatch_attempts%ROWTYPE;
        v_now timestamptz;
        v_number integer;
        v_attempt_id uuid := public.gen_random_uuid();
      BEGIN
        IF p_system_invocation_id IS DISTINCT FROM p_outbox_event_id
           OR p_lease_token IS NULL
           OR p_lease_owner IS NULL
           OR char_length(btrim(p_lease_owner)) NOT BETWEEN 1 AND 200 THEN
          RAISE EXCEPTION 'preparation_dispatch_candidate_claim_invalid' USING ERRCODE = '42501';
        END IF;

        SELECT * INTO v_event
          FROM public.outbox_events
         WHERE id = p_outbox_event_id
         FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'preparation_dispatch_candidate_event_missing' USING ERRCODE = '23514';
        END IF;
        v_now := clock_timestamp();
        IF v_event.event_type <> 'preparation.dispatch_requested'
           OR v_event.aggregate_type <> 'PreparationDispatch'
           OR v_event.status <> 'pending'
           OR v_event.available_at > v_now THEN
          RAISE EXCEPTION 'preparation_dispatch_candidate_event_inconsistent' USING ERRCODE = '23514';
        END IF;
        IF EXISTS (
          SELECT 1 FROM public.preparation_dispatch_quarantines
           WHERE outbox_event_id = v_event.id
        ) THEN
          RETURN NULL;
        END IF;

        PERFORM 1 FROM public.preparation_dispatches
         WHERE id = v_event.aggregate_id
         FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'preparation_dispatch_candidate_dispatch_missing' USING ERRCODE = '23514';
        END IF;

        SELECT * INTO v_latest
          FROM public.preparation_dispatch_attempts
         WHERE outbox_event_id = v_event.id
         ORDER BY attempt_number DESC
         LIMIT 1
         FOR UPDATE;
        v_now := clock_timestamp();
        IF FOUND AND v_latest.status = 'started' THEN
          IF v_latest.lease_expires_at > v_now THEN
            RETURN NULL;
          END IF;
          UPDATE public.preparation_dispatch_attempts
             SET status = 'failed', completed_at = v_now,
                 failure_classification = 'transient', error_code = 'worker_lease_expired',
                 failure_reference = public.gen_random_uuid(), updated_at = v_now
           WHERE id = v_latest.id;
        END IF;
        IF FOUND AND v_latest.status = 'failed'
           AND v_latest.failure_classification <> 'transient' THEN
          RETURN NULL;
        END IF;
        IF FOUND AND v_latest.status = 'succeeded' THEN
          RETURN NULL;
        END IF;

        SELECT count(*)::integer + 1 INTO v_number
          FROM public.preparation_dispatch_attempts
         WHERE outbox_event_id = v_event.id;
        IF v_number > 8 THEN
          RETURN NULL;
        END IF;

        INSERT INTO public.preparation_dispatch_attempts (
          id, preparation_dispatch_id, outbox_event_id, attempt_number, status,
          idempotency_key, actor_type, actor_id, system_invocation_id,
          lease_token, lease_owner, lease_expires_at, heartbeat_at,
          started_at, created_at, updated_at
        ) VALUES (
          v_attempt_id, v_event.aggregate_id, v_event.id, v_number, 'started',
          'delivery/' || v_event.id::text || '/' || v_number::text,
          'system', NULL, p_system_invocation_id,
          p_lease_token, btrim(p_lease_owner), v_now + interval '2 minutes', v_now,
          v_now, v_now, v_now
        );
        RETURN v_attempt_id;
      END;
      $function$;

      CREATE FUNCTION public.preparation_heartbeat_dispatch_delivery(
        p_attempt_id uuid,
        p_lease_token uuid
      ) RETURNS boolean
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_attempt public.preparation_dispatch_attempts%ROWTYPE;
        v_now timestamptz;
      BEGIN
        SELECT * INTO STRICT v_attempt
          FROM public.preparation_dispatch_attempts
         WHERE id = p_attempt_id
         FOR UPDATE;
        v_now := clock_timestamp();
        IF v_attempt.status <> 'started'
           OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
           OR v_attempt.lease_expires_at <= v_now THEN
          RAISE EXCEPTION 'preparation_dispatch_lease_inactive' USING ERRCODE = '42501';
        END IF;
        UPDATE public.preparation_dispatch_attempts
           SET heartbeat_at = v_now, updated_at = v_now
         WHERE id = p_attempt_id;
        RETURN TRUE;
      EXCEPTION WHEN no_data_found THEN
        RAISE EXCEPTION 'preparation_dispatch_lease_missing' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.preparation_succeed_dispatch_delivery(
        p_attempt_id uuid,
        p_lease_token uuid
      ) RETURNS boolean
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_attempt public.preparation_dispatch_attempts%ROWTYPE;
        v_now timestamptz;
        v_owner_bypass boolean;
      BEGIN
        SELECT session_user = pg_get_userbyid(tables.relowner)
            OR pg_has_role(session_user, pg_get_userbyid(tables.relowner), 'MEMBER')
          INTO v_owner_bypass
          FROM pg_class AS tables
         WHERE tables.oid = 'public.preparation_dispatch_attempts'::regclass;
        SELECT * INTO STRICT v_attempt
          FROM public.preparation_dispatch_attempts
         WHERE id = p_attempt_id
         FOR UPDATE;
        v_now := clock_timestamp();
        IF v_attempt.status <> 'started'
           OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
           OR v_attempt.lease_expires_at <= v_now
           OR (NOT v_owner_bypass AND NOT EXISTS (
             SELECT 1 FROM public.preparation_transition_contexts AS contexts
              WHERE contexts.backend_pid = pg_backend_pid()
                AND contexts.transaction_id = txid_current()
                AND contexts.context_kind = 'intake'
                AND contexts.dispatch_attempt_id = p_attempt_id
                AND contexts.lease_token = p_lease_token
                AND contexts.completed_at IS NULL
           )) THEN
          RAISE EXCEPTION 'Preparation dispatch lease or transition context is inactive'
            USING ERRCODE = '42501';
        END IF;
        UPDATE public.preparation_dispatch_attempts
           SET status = 'succeeded', completed_at = v_now, updated_at = v_now
         WHERE id = p_attempt_id;
        RETURN TRUE;
      EXCEPTION WHEN no_data_found THEN
        RAISE EXCEPTION 'Preparation dispatch lease is missing' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.preparation_fail_dispatch_delivery(
        p_attempt_id uuid,
        p_lease_token uuid,
        p_classification varchar,
        p_error_code varchar,
        p_failure_reference uuid
      ) RETURNS boolean
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context_id uuid;
        v_outbox_event_id uuid;
        v_attempt public.preparation_dispatch_attempts%ROWTYPE;
        v_now timestamptz;
        v_retry_at timestamptz;
        v_backoff integer[] := ARRAY[5, 15, 45, 120, 300, 600, 1200, 1800];
        v_error_code varchar := btrim(p_error_code);
      BEGIN
        SELECT outbox_event_id INTO STRICT v_outbox_event_id
          FROM public.preparation_dispatch_attempts
         WHERE id = p_attempt_id;
        PERFORM 1 FROM public.outbox_events
         WHERE id = v_outbox_event_id
         FOR UPDATE;
        SELECT * INTO STRICT v_attempt
          FROM public.preparation_dispatch_attempts
         WHERE id = p_attempt_id
         FOR UPDATE;
        v_now := clock_timestamp();
        IF v_attempt.status <> 'started'
           OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
           OR v_attempt.lease_expires_at <= v_now
           OR v_attempt.attempt_number NOT BETWEEN 1 AND 8
           OR p_classification IS NULL
           OR p_error_code IS NULL OR char_length(btrim(p_error_code)) NOT BETWEEN 1 AND 120
           OR NOT (
             (p_classification = 'transient' AND v_error_code IN (
               'order_snapshot_unavailable', 'intake_dependency_unavailable'
             ))
             OR (p_classification = 'unsupported' AND v_error_code = 'order_snapshot_unsupported')
             OR (p_classification = 'permanent' AND v_error_code = 'dispatch_missing')
             OR (p_classification = 'evidence_integrity' AND v_error_code IN (
               'attempt_identity_inconsistent', 'outbox_event_inconsistent',
               'outbox_payload_inconsistent', 'order_snapshot_inconsistent',
               'order_snapshot_missing', 'order_snapshot_scope_inconsistent',
               'existing_ticket_inconsistent', 'dispatch_not_pending',
               'transaction_integrity_failure'
             ))
           )
           OR p_failure_reference IS NULL THEN
          RAISE EXCEPTION 'preparation_dispatch_lease_inactive' USING ERRCODE = '42501';
        END IF;
        UPDATE public.preparation_dispatch_attempts
           SET status = 'failed', completed_at = v_now,
               failure_classification = p_classification, error_code = v_error_code,
               failure_reference = p_failure_reference, updated_at = v_now
         WHERE id = p_attempt_id;
        IF p_classification = 'transient' THEN
          v_retry_at := v_now + make_interval(secs => v_backoff[v_attempt.attempt_number]);
          v_context_id := public.gen_random_uuid();
          INSERT INTO public.preparation_delivery_contexts (
            id, backend_pid, transaction_id, outbox_event_id, mutation_kind, opened_at
          ) VALUES (
            v_context_id, pg_backend_pid(), txid_current(), v_outbox_event_id,
            'retry_schedule', statement_timestamp()
          );
          UPDATE public.outbox_events
             SET available_at = v_retry_at, updated_at = v_now
           WHERE id = v_outbox_event_id AND status = 'pending';
          UPDATE public.preparation_delivery_contexts
             SET completed_at = statement_timestamp()
           WHERE id = v_context_id;
        END IF;
        RETURN TRUE;
      EXCEPTION WHEN no_data_found THEN
        RAISE EXCEPTION 'preparation_dispatch_lease_missing' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.preparation_quarantine_dispatch_event(
        p_outbox_event_id uuid
      ) RETURNS uuid
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_event public.outbox_events%ROWTYPE;
        v_latest public.preparation_dispatch_attempts%ROWTYPE;
        v_attempt_count integer;
        v_quarantine_id uuid;
        v_reason_code varchar;
        v_failure_reference uuid;
        v_dispatch_id uuid;
      BEGIN
        SELECT * INTO STRICT v_event
          FROM public.outbox_events
         WHERE id = p_outbox_event_id
         FOR UPDATE;
        IF v_event.event_type <> 'preparation.dispatch_requested'
           OR v_event.status <> 'pending' THEN
          RAISE EXCEPTION 'preparation_dispatch_quarantine_invalid' USING ERRCODE = '42501';
        END IF;
        SELECT id INTO v_quarantine_id
          FROM public.preparation_dispatch_quarantines
         WHERE outbox_event_id = p_outbox_event_id;
        IF FOUND THEN
          RETURN v_quarantine_id;
        END IF;

        SELECT id INTO v_dispatch_id
          FROM public.preparation_dispatches
         WHERE id = v_event.aggregate_id;
        IF v_event.aggregate_type <> 'PreparationDispatch' THEN
          v_reason_code := 'outbox_event_inconsistent';
          v_failure_reference := public.gen_random_uuid();
        ELSIF v_dispatch_id IS NULL THEN
          v_reason_code := 'dispatch_missing';
          v_failure_reference := public.gen_random_uuid();
        ELSE
          SELECT count(*)::integer INTO v_attempt_count
            FROM public.preparation_dispatch_attempts
           WHERE outbox_event_id = v_event.id;
          SELECT * INTO v_latest
            FROM public.preparation_dispatch_attempts
           WHERE outbox_event_id = v_event.id
           ORDER BY attempt_number DESC
           LIMIT 1
           FOR UPDATE;
          IF NOT FOUND OR v_latest.status <> 'failed' THEN
            RAISE EXCEPTION 'preparation_dispatch_quarantine_ineligible' USING ERRCODE = '42501';
          END IF;
          IF v_attempt_count >= 8 THEN
            v_reason_code := 'retry_budget_exhausted';
          ELSIF v_latest.failure_classification IN (
            'unsupported', 'evidence_integrity', 'permanent'
          ) THEN
            v_reason_code := v_latest.error_code;
          ELSE
            RAISE EXCEPTION 'preparation_dispatch_quarantine_ineligible' USING ERRCODE = '42501';
          END IF;
          v_failure_reference := v_latest.failure_reference;
        END IF;

        v_quarantine_id := public.gen_random_uuid();
        INSERT INTO public.preparation_dispatch_quarantines (
          id, outbox_event_id, preparation_dispatch_id, reason_code,
          failure_reference, system_invocation_id, payload_digest,
          quarantined_at, created_at
        ) VALUES (
          v_quarantine_id, v_event.id, v_dispatch_id, v_reason_code,
          v_failure_reference, v_event.id,
          encode(sha256(convert_to(v_event.payload::text, 'UTF8')), 'hex'),
          clock_timestamp(), clock_timestamp()
        );
        RETURN v_quarantine_id;
      EXCEPTION WHEN no_data_found THEN
        RAISE EXCEPTION 'preparation_dispatch_quarantine_event_missing' USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.preparation_claim_dispatch_delivery(
        uuid, uuid, uuid, varchar
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_heartbeat_dispatch_delivery(uuid, uuid) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_succeed_dispatch_delivery(uuid, uuid) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_fail_dispatch_delivery(
        uuid, uuid, varchar, varchar, uuid
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_quarantine_dispatch_event(uuid) FROM PUBLIC;
    SQL
  end
end
