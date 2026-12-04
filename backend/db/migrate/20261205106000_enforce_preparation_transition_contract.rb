class EnforcePreparationTransitionContract < ActiveRecord::Migration[8.1]
  LOCK_TIMEOUT = "5s"
  STATEMENT_TIMEOUT = "5min"

  def up
    execute "SET LOCAL lock_timeout = '#{LOCK_TIMEOUT}'"
    execute "SET LOCAL statement_timeout = '#{STATEMENT_TIMEOUT}'"
    execute "LOCK TABLE public.outbox_events IN SHARE ROW EXCLUSIVE MODE"
    execute "LOCK TABLE public.preparation_dispatches IN SHARE ROW EXCLUSIVE MODE"
    execute "LOCK TABLE public.orders IN SHARE ROW EXCLUSIVE MODE"
    execute "LOCK TABLE public.preparation_tickets IN ACCESS EXCLUSIVE MODE"
    execute "LOCK TABLE public.preparation_items IN ACCESS EXCLUSIVE MODE"
    execute "LOCK TABLE public.preparation_execution_receipts IN ACCESS EXCLUSIVE MODE"
    reject_inconsistent_history!
    create_context_table!
    create_delivery_context_table!
    create_audit_receipt_contracts!
    create_transition_functions!
    create_guard_triggers!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Preparation transition contexts bind retained business, receipt, and Audit evidence"
  end

  private

  def reject_inconsistent_history!
    count = select_value(<<~SQL).to_i
      SELECT count(*)
        FROM public.preparation_tickets AS tickets
       WHERE NOT EXISTS (
         SELECT 1 FROM public.preparation_dispatches AS dispatches
          WHERE dispatches.id = tickets.preparation_dispatch_id
            AND dispatches.order_id = tickets.order_id
            AND dispatches.branch_id = tickets.branch_id
            AND dispatches.status = 'dispatched'
       )
          OR NOT EXISTS (
            SELECT 1 FROM public.outbox_events AS events
             WHERE events.aggregate_type = 'PreparationDispatch'
               AND events.aggregate_id = tickets.preparation_dispatch_id
               AND events.event_type = 'preparation.dispatch_requested'
               AND events.status = 'published'
          )
          OR NOT EXISTS (
            SELECT 1 FROM public.organization_audit_events AS audit
             WHERE audit.organization_id = tickets.organization_id
               AND audit.producer_key = 'preparation.dispatch_consumer'
               AND audit.event_type = 'preparation.ticket.created'
               AND audit.event_version = 1
               AND audit.actor_type = 'system'
               AND audit.actor_user_id IS NULL
               AND audit.actor_session_id IS NULL
               AND audit.system_producer_key = 'preparation.dispatch_consumer'
               AND audit.system_producer_version = 1
               AND audit.system_invocation_id IN (
                 SELECT events.id FROM public.outbox_events AS events
                  WHERE events.aggregate_type = 'PreparationDispatch'
                    AND events.aggregate_id = tickets.preparation_dispatch_id
                    AND events.event_type = 'preparation.dispatch_requested'
               )
               AND audit.correlation_id = tickets.preparation_dispatch_id
               AND audit.causation_id = audit.system_invocation_id
               AND audit.target_type = 'preparation.ticket'
               AND audit.target_id = tickets.id
               AND audit.outcome = 'succeeded'
               AND audit.metadata->>'dispatch_reference' = tickets.preparation_dispatch_id::text
               AND audit.metadata->>'outbox_event_reference' = audit.system_invocation_id::text
               AND audit.metadata->>'source_snapshot_fingerprint' =
                   tickets.source_snapshot_fingerprint
          )
          OR (SELECT count(*) FROM public.preparation_items AS items
               WHERE items.preparation_ticket_id = tickets.id) <>
             (SELECT count(*) FROM public.order_items AS source
               WHERE source.order_id = tickets.order_id AND source.confirmed_at IS NOT NULL)
          OR EXISTS (
            SELECT 1 FROM public.order_items AS source
             WHERE source.order_id = tickets.order_id AND source.confirmed_at IS NOT NULL
               AND NOT EXISTS (
                 SELECT 1 FROM public.preparation_items AS items
                  WHERE items.preparation_ticket_id = tickets.id
                    AND items.source_order_item_id = source.id
                    AND items.order_id = source.order_id
                    AND items.quantity = source.quantity
                    AND items.product_id = source.product_id
                    AND items.product_name_snapshot = source.product_name_snapshot
                    AND items.variant_id = source.variant_id
                    AND items.variant_name_snapshot = source.variant_name_snapshot
                    AND items.modifier_snapshot = source.modifier_snapshot
                    AND items.source_confirmed_at IS NOT DISTINCT FROM source.confirmed_at
                    AND items.source_price_version_id = source.price_version_id
                    AND items.source_publication_decision_reference =
                        source.publication_decision_reference
                    AND items.source_quote_evidence_fingerprint = source.quote_evidence_fingerprint
                    AND items.note IS NOT DISTINCT FROM source.note
               )
          )
    SQL
    return if count.zero?

    raise ActiveRecord::MigrationError,
      "Preparation transition preflight found #{count} Ticket(s) with incomplete retained source evidence"
  end

  def create_context_table!
    create_table :preparation_transition_contexts, id: :uuid do |table|
      table.integer :backend_pid, null: false
      table.bigint :transaction_id, null: false
      table.string :context_kind, null: false, limit: 16
      table.string :operation_type, null: false, limit: 32
      table.uuid :organization_id
      table.uuid :branch_id
      table.uuid :outbox_event_id
      table.uuid :preparation_dispatch_id
      table.uuid :dispatch_attempt_id
      table.uuid :lease_token
      table.uuid :preparation_ticket_id
      table.uuid :preparation_item_id
      table.uuid :actor_id
      table.uuid :session_id
      table.uuid :correlation_id
      table.string :capability, limit: 120
      table.string :authority_kind, limit: 32
      table.uuid :role_assignment_reference
      table.uuid :employee_reference
      table.uuid :assurance_reference
      table.string :idempotency_key, limit: 200
      table.string :request_fingerprint, limit: 64
      table.jsonb :before_state
      table.string :source_snapshot_fingerprint, limit: 64
      table.boolean :ticket_existed_at_open, null: false, default: false
      table.uuid :audit_event_id
      table.timestamp :opened_at, null: false, precision: 6
      table.timestamp :completed_at, precision: 6
    end
    add_index :preparation_transition_contexts,
      [ :backend_pid, :transaction_id ],
      unique: true,
      name: "index_preparation_transition_contexts_on_backend_transaction"
    add_check_constraint :preparation_transition_contexts,
      "context_kind IN ('intake', 'execution')",
      name: "preparation_transition_contexts_kind_allowed"
    add_check_constraint :preparation_transition_contexts,
      <<~SQL.squish,
        (context_kind = 'intake'
          AND operation_type = 'dispatch_accept'
          AND outbox_event_id IS NOT NULL AND preparation_dispatch_id IS NOT NULL
          AND dispatch_attempt_id IS NOT NULL AND lease_token IS NOT NULL
          AND actor_id IS NULL AND session_id IS NULL AND capability IS NULL
          AND idempotency_key IS NULL AND request_fingerprint IS NULL
          AND before_state IS NULL)
        OR (context_kind = 'execution'
          AND operation_type IN ('item_start', 'item_complete', 'ticket_complete')
          AND organization_id IS NOT NULL AND branch_id IS NOT NULL
          AND preparation_ticket_id IS NOT NULL AND actor_id IS NOT NULL
          AND session_id IS NOT NULL AND correlation_id IS NOT NULL
          AND capability = 'pos.preparation.work.execute'
          AND authority_kind IN ('owner', 'branch_manager', 'staff')
          AND role_assignment_reference IS NOT NULL
          AND idempotency_key IS NOT NULL
          AND request_fingerprint ~ '^[0-9a-f]{64}$'
          AND jsonb_typeof(before_state) = 'object'
          AND ((operation_type = 'ticket_complete' AND preparation_item_id IS NULL)
            OR (operation_type IN ('item_start', 'item_complete') AND preparation_item_id IS NOT NULL)))
      SQL
      name: "preparation_transition_contexts_shape"
    add_check_constraint :preparation_transition_contexts,
      "source_snapshot_fingerprint IS NULL OR source_snapshot_fingerprint ~ '^[0-9a-f]{64}$'",
      name: "preparation_transition_contexts_snapshot_fingerprint"
    add_foreign_key :preparation_transition_contexts, :outbox_events, on_delete: :restrict
    add_foreign_key :preparation_transition_contexts, :preparation_dispatches, on_delete: :restrict
    add_foreign_key :preparation_transition_contexts, :preparation_dispatch_attempts,
      column: :dispatch_attempt_id,
      on_delete: :restrict
    add_foreign_key :preparation_transition_contexts, :preparation_tickets,
      column: :preparation_ticket_id,
      on_delete: :restrict
    add_foreign_key :preparation_transition_contexts, :preparation_items,
      column: :preparation_item_id,
      on_delete: :restrict
    execute "REVOKE ALL ON TABLE public.preparation_transition_contexts FROM PUBLIC"
  end

  def create_delivery_context_table!
    create_table :preparation_delivery_contexts, id: :uuid do |table|
      table.integer :backend_pid, null: false
      table.bigint :transaction_id, null: false
      table.uuid :outbox_event_id, null: false
      table.string :mutation_kind, null: false, limit: 32
      table.timestamp :opened_at, null: false, precision: 6
      table.timestamp :completed_at, precision: 6
    end
    add_index :preparation_delivery_contexts,
      [ :backend_pid, :transaction_id ],
      unique: true,
      name: "index_preparation_delivery_contexts_on_backend_transaction"
    add_foreign_key :preparation_delivery_contexts, :outbox_events, on_delete: :restrict
    add_check_constraint :preparation_delivery_contexts,
      "mutation_kind = 'retry_schedule'",
      name: "preparation_delivery_contexts_kind_allowed"
    execute "REVOKE ALL ON TABLE public.preparation_delivery_contexts FROM PUBLIC"
  end

  def create_audit_receipt_contracts!
    execute <<~SQL
      CREATE FUNCTION public.audit_evidence_preparation_system_receipt_matches(
        p_event_id uuid,
        p_organization_id uuid,
        p_ticket_id uuid,
        p_dispatch_id uuid,
        p_outbox_event_id uuid,
        p_source_snapshot_fingerprint varchar,
        p_transaction_id bigint,
        p_require_current_transaction boolean
      ) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT EXISTS (
          SELECT 1 FROM public.organization_audit_events AS events
           WHERE events.id = p_event_id
             AND events.organization_id = p_organization_id
             AND events.actor_type = 'system'
             AND events.actor_user_id IS NULL
             AND events.actor_session_id IS NULL
             AND events.system_producer_key = 'preparation.dispatch_consumer'
             AND events.system_producer_version = 1
             AND events.system_invocation_id = p_outbox_event_id
             AND events.producer_key = 'preparation.dispatch_consumer'
             AND events.event_type = 'preparation.ticket.created'
             AND events.event_version = 1
             AND events.target_type = 'preparation.ticket'
             AND events.target_id = p_ticket_id
             AND events.correlation_id = p_dispatch_id
             AND events.causation_id = p_outbox_event_id
             AND events.outcome = 'succeeded'
             AND events.metadata->>'operation' = 'ticket_create'
             AND events.metadata->>'dispatch_reference' = p_dispatch_id::text
             AND events.metadata->>'outbox_event_reference' = p_outbox_event_id::text
             AND events.metadata->>'source_snapshot_fingerprint' = p_source_snapshot_fingerprint
             AND (
               NOT p_require_current_transaction
               OR events.xmin::text::bigint = mod(p_transaction_id, 4294967296)
             )
        );
      $function$;

      CREATE FUNCTION public.audit_evidence_preparation_human_receipt_matches(
        p_event_id uuid,
        p_organization_id uuid,
        p_actor_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_branch_id uuid,
        p_ticket_id uuid,
        p_item_id uuid,
        p_operation varchar,
        p_capability varchar,
        p_authority_kind varchar,
        p_role_assignment_reference uuid,
        p_employee_reference uuid,
        p_assurance_reference uuid,
        p_idempotency_key varchar,
        p_before_state jsonb,
        p_after_state jsonb,
        p_transaction_id bigint
      ) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT EXISTS (
          SELECT 1 FROM public.organization_audit_events AS events
           WHERE events.id = p_event_id
             AND events.organization_id = p_organization_id
             AND events.actor_type = 'human'
             AND events.actor_user_id = p_actor_id
             AND events.actor_session_id = p_session_id
             AND events.correlation_id = p_correlation_id
             AND events.producer_key = 'preparation.pos_operations'
             AND events.event_version = 1
             AND events.event_type = CASE p_operation
               WHEN 'item_start' THEN 'preparation.item.started'
               WHEN 'item_complete' THEN 'preparation.item.completed'
               WHEN 'ticket_complete' THEN 'preparation.ticket.completed'
             END
             AND events.target_type = CASE WHEN p_item_id IS NULL
               THEN 'preparation.ticket' ELSE 'preparation.item' END
             AND events.target_id = COALESCE(p_item_id, p_ticket_id)
             AND events.idempotency_key =
               'preparation/' || p_operation || '/' || p_ticket_id || '/' ||
               encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex')
             AND events.outcome = 'succeeded'
             AND events.metadata->>'operation' = p_operation
             AND events.metadata->>'branch_reference' = p_branch_id::text
             AND events.metadata->>'ticket_reference' = p_ticket_id::text
             AND events.metadata->>'item_reference' = COALESCE(p_item_id::text, 'none')
             AND events.metadata->>'capability' = p_capability
             AND events.metadata->>'authority_kind' = p_authority_kind
             AND events.metadata->>'role_assignment_reference' = p_role_assignment_reference::text
             AND events.metadata->>'employee_reference' = COALESCE(p_employee_reference::text, 'none')
             AND events.metadata->>'assurance_reference' = COALESCE(p_assurance_reference::text, 'none')
             AND events.metadata->>'authorization_reference' = p_correlation_id::text
             AND (events.metadata->>'before_state')::jsonb = p_before_state
             AND (events.metadata->>'after_state')::jsonb = p_after_state
             AND events.metadata->>'before_state_digest' = encode(
               sha256(convert_to(events.metadata->>'before_state', 'UTF8')), 'hex'
             )
             AND events.metadata->>'after_state_digest' = encode(
               sha256(convert_to(events.metadata->>'after_state', 'UTF8')), 'hex'
             )
             AND events.xmin::text::bigint = mod(p_transaction_id, 4294967296)
        );
      $function$;

      CREATE FUNCTION public.audit_evidence_find_preparation_system_receipt(
        p_organization_id uuid,
        p_ticket_id uuid,
        p_dispatch_id uuid,
        p_outbox_event_id uuid,
        p_source_snapshot_fingerprint varchar
      ) RETURNS uuid
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT events.id
          FROM public.organization_audit_events AS events
         WHERE public.audit_evidence_preparation_system_receipt_matches(
           events.id, p_organization_id, p_ticket_id, p_dispatch_id,
           p_outbox_event_id, p_source_snapshot_fingerprint, 0, false
         )
         ORDER BY events.recorded_at, events.id
         LIMIT 1;
      $function$;

      CREATE FUNCTION public.preparation_append_intake_audit(
        p_context_id uuid,
        p_event_id uuid, p_organization_id uuid, p_registration_id uuid,
        p_registration_failure_class varchar, p_producer_key varchar,
        p_stable_attempt_key varchar, p_event_type varchar, p_event_version smallint,
        p_occurred_at timestamptz, p_system_producer_key varchar,
        p_system_producer_version smallint, p_system_invocation_id uuid,
        p_correlation_id uuid, p_causation_id uuid, p_target_type varchar,
        p_target_id uuid, p_outcome varchar, p_metadata jsonb
      ) RETURNS TABLE(event_id uuid, recorded_at timestamptz, disposition varchar)
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER PARALLEL UNSAFE
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context public.preparation_transition_contexts%ROWTYPE;
        v_ticket public.preparation_tickets%ROWTYPE;
        v_appended_event_id uuid;
        v_recorded_at timestamptz;
        v_disposition varchar;
      BEGIN
        SELECT * INTO STRICT v_context FROM public.preparation_transition_contexts
         WHERE id = p_context_id
           AND backend_pid = pg_backend_pid()
           AND transaction_id = txid_current()
           AND context_kind = 'intake'
           AND completed_at IS NULL;
        SELECT * INTO STRICT v_ticket FROM public.preparation_tickets
         WHERE preparation_dispatch_id = v_context.preparation_dispatch_id;
        IF p_organization_id IS DISTINCT FROM v_ticket.organization_id
           OR p_registration_id IS DISTINCT FROM 'c5000000-0000-4000-8000-000000000201'::uuid
           OR p_registration_failure_class IS DISTINCT FROM 'security_critical'
           OR p_producer_key IS DISTINCT FROM 'preparation.dispatch_consumer'
           OR p_stable_attempt_key IS DISTINCT FROM
              'preparation/ticket_created/' || v_context.preparation_dispatch_id::text
           OR p_event_type IS DISTINCT FROM 'preparation.ticket.created'
           OR p_event_version IS DISTINCT FROM 1
           OR p_system_producer_key IS DISTINCT FROM 'preparation.dispatch_consumer'
           OR p_system_producer_version IS DISTINCT FROM 1
           OR p_system_invocation_id IS DISTINCT FROM v_context.outbox_event_id
           OR p_correlation_id IS DISTINCT FROM v_context.preparation_dispatch_id
           OR p_causation_id IS DISTINCT FROM v_context.outbox_event_id
           OR p_target_type IS DISTINCT FROM 'preparation.ticket'
           OR p_target_id IS DISTINCT FROM v_ticket.id
           OR p_outcome IS DISTINCT FROM 'succeeded'
           OR p_metadata->>'operation' IS DISTINCT FROM 'ticket_create'
           OR p_metadata->>'branch_reference' IS DISTINCT FROM v_ticket.branch_id::text
           OR p_metadata->>'dispatch_reference' IS DISTINCT FROM
              v_context.preparation_dispatch_id::text
           OR p_metadata->>'outbox_event_reference' IS DISTINCT FROM
              v_context.outbox_event_id::text
           OR p_metadata->>'order_reference' IS DISTINCT FROM v_ticket.order_id::text
           OR p_metadata->>'source_snapshot_fingerprint' IS DISTINCT FROM
              v_context.source_snapshot_fingerprint THEN
          RAISE EXCEPTION 'Preparation intake Audit append is outside its transition context'
            USING ERRCODE = '42501';
        END IF;
        SELECT appended.event_id, appended.recorded_at, appended.disposition
          INTO STRICT v_appended_event_id, v_recorded_at, v_disposition
          FROM public.audit_evidence_append_system_organization_event(
            p_event_id, p_organization_id, p_registration_id,
            p_registration_failure_class, p_producer_key, p_stable_attempt_key,
            p_event_type, p_event_version, p_occurred_at, p_system_producer_key,
            p_system_producer_version, p_system_invocation_id, p_correlation_id,
            p_causation_id, p_target_type, p_target_id, p_outcome, p_metadata
          ) AS appended;
        IF v_appended_event_id IS DISTINCT FROM p_event_id
           OR v_disposition IS DISTINCT FROM 'inserted_in_current_transaction' THEN
          RAISE EXCEPTION 'Preparation intake Audit must be inserted in its transition transaction'
            USING ERRCODE = '42501';
        END IF;
        UPDATE public.preparation_transition_contexts
           SET audit_event_id = v_appended_event_id
         WHERE id = v_context.id AND audit_event_id IS NULL;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Preparation intake Audit context is already bound'
            USING ERRCODE = '42501';
        END IF;
        RETURN QUERY SELECT v_appended_event_id, v_recorded_at, v_disposition;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Preparation intake Audit context is required'
          USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.audit_evidence_preparation_system_receipt_matches(
        uuid, uuid, uuid, uuid, uuid, varchar, bigint, boolean
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.audit_evidence_preparation_human_receipt_matches(
        uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar, varchar,
        uuid, uuid, uuid, varchar, jsonb, jsonb, bigint
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.audit_evidence_find_preparation_system_receipt(
        uuid, uuid, uuid, uuid, varchar
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_append_intake_audit(
        uuid, uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint,
        timestamptz, varchar, smallint, uuid, uuid, uuid, varchar, uuid, varchar, jsonb
      ) FROM PUBLIC;
    SQL
  end

  def create_transition_functions!
    create_snapshot_lock_function!
    create_open_intake_function!
    create_open_execution_function!
    create_completion_functions!
    create_context_completion_trigger!
  end

  def create_snapshot_lock_function!
    execute <<~SQL
      CREATE FUNCTION public.preparation_lock_order_snapshot(p_order_id uuid)
      RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        PERFORM 1 FROM public.orders WHERE id = p_order_id FOR SHARE;
        IF NOT FOUND THEN
          RETURN FALSE;
        END IF;
        PERFORM 1 FROM public.order_items
         WHERE order_id = p_order_id
         ORDER BY created_at, id
         FOR SHARE;
        RETURN TRUE;
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.preparation_lock_order_snapshot(uuid) FROM PUBLIC;
    SQL
  end

  def create_open_intake_function!
    execute <<~SQL
      CREATE FUNCTION public.preparation_open_intake_transition(
        p_outbox_event_id uuid,
        p_attempt_id uuid,
        p_lease_token uuid,
        p_system_invocation_id uuid
      ) RETURNS uuid
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context_id uuid := public.gen_random_uuid();
        v_event public.outbox_events%ROWTYPE;
        v_attempt public.preparation_dispatch_attempts%ROWTYPE;
        v_ticket_id uuid;
      BEGIN
        SELECT * INTO STRICT v_event FROM public.outbox_events
         WHERE id = p_outbox_event_id FOR UPDATE;
        IF v_event.event_type <> 'preparation.dispatch_requested'
           OR v_event.aggregate_type <> 'PreparationDispatch'
           OR v_event.status NOT IN ('pending', 'published')
           OR p_system_invocation_id IS DISTINCT FROM p_outbox_event_id THEN
          RAISE EXCEPTION 'Preparation intake event is invalid' USING ERRCODE = '42501';
        END IF;
        PERFORM 1 FROM public.preparation_dispatches
         WHERE id = v_event.aggregate_id FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Preparation intake Dispatch is missing' USING ERRCODE = '42501';
        END IF;
        SELECT * INTO STRICT v_attempt FROM public.preparation_dispatch_attempts
         WHERE id = p_attempt_id FOR UPDATE;
        IF v_attempt.outbox_event_id IS DISTINCT FROM v_event.id
           OR v_attempt.preparation_dispatch_id IS DISTINCT FROM v_event.aggregate_id
           OR v_attempt.system_invocation_id IS DISTINCT FROM p_system_invocation_id
           OR v_attempt.status <> 'started'
           OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
           OR v_attempt.lease_expires_at <= statement_timestamp() THEN
          RAISE EXCEPTION 'Active fenced Preparation intake lease is required' USING ERRCODE = '42501';
        END IF;
        SELECT id INTO v_ticket_id FROM public.preparation_tickets
         WHERE preparation_dispatch_id = v_event.aggregate_id;

        INSERT INTO public.preparation_transition_contexts (
          id, backend_pid, transaction_id, context_kind, operation_type,
          outbox_event_id, preparation_dispatch_id, dispatch_attempt_id, lease_token,
          preparation_ticket_id, ticket_existed_at_open, opened_at
        ) VALUES (
          v_context_id, pg_backend_pid(), txid_current(), 'intake', 'dispatch_accept',
          v_event.id, v_event.aggregate_id, v_attempt.id, p_lease_token,
          v_ticket_id, v_ticket_id IS NOT NULL, statement_timestamp()
        );
        RETURN v_context_id;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Preparation intake context is required' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.preparation_bind_intake_snapshot(
        p_context_id uuid,
        p_source_snapshot_fingerprint varchar
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        UPDATE public.preparation_transition_contexts
           SET source_snapshot_fingerprint = p_source_snapshot_fingerprint
         WHERE id = p_context_id
           AND backend_pid = pg_backend_pid()
           AND transaction_id = txid_current()
           AND context_kind = 'intake'
           AND source_snapshot_fingerprint IS NULL
           AND p_source_snapshot_fingerprint ~ '^[0-9a-f]{64}$';
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Preparation intake snapshot context is invalid' USING ERRCODE = '42501';
        END IF;
        RETURN TRUE;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.preparation_open_intake_transition(
        uuid, uuid, uuid, uuid
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_bind_intake_snapshot(uuid, varchar) FROM PUBLIC;
    SQL
  end

  def create_open_execution_function!
    execute <<~SQL
      CREATE FUNCTION public.preparation_open_execution_transition(
        p_operation_type varchar,
        p_session_secret varchar,
        p_organization_id uuid,
        p_branch_id uuid,
        p_ticket_id uuid,
        p_item_id uuid,
        p_actor_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_capability varchar,
        p_authority_kind varchar,
        p_role_assignment_reference uuid,
        p_employee_reference uuid,
        p_assurance_reference uuid,
        p_authorized_at timestamptz,
        p_idempotency_key varchar,
        p_request_fingerprint varchar,
        p_before_state jsonb
      ) RETURNS uuid
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context_id uuid := public.gen_random_uuid();
        v_role public.role_assignments%ROWTYPE;
      BEGIN
        IF p_operation_type NOT IN ('item_start', 'item_complete', 'ticket_complete')
           OR p_capability <> 'pos.preparation.work.execute'
           OR p_authority_kind NOT IN ('owner', 'branch_manager', 'staff')
           OR (p_operation_type = 'ticket_complete') IS DISTINCT FROM (p_item_id IS NULL)
           OR p_request_fingerprint !~ '^[0-9a-f]{64}$'
           OR jsonb_typeof(p_before_state) <> 'object'
           OR char_length(p_idempotency_key) NOT BETWEEN 16 AND 200 THEN
          RAISE EXCEPTION 'Preparation execution operation is not approved' USING ERRCODE = '42501';
        END IF;

        PERFORM 1 FROM public.authentication_sessions AS sessions
          JOIN public.users AS users ON users.id = sessions.user_id
         WHERE sessions.id = p_session_id
           AND sessions.user_id = p_actor_id
           AND sessions.secret_verifier_digest = encode(
             sha256(convert_to(p_session_secret, 'UTF8')), 'hex'
           )
           AND sessions.revoked_at IS NULL
           AND statement_timestamp() < sessions.idle_expires_at
           AND statement_timestamp() < sessions.absolute_expires_at
           AND users.organization_id = p_organization_id
           AND users.status = 'active'
         FOR SHARE OF sessions, users;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Verified live Session is required for Preparation execution'
            USING ERRCODE = '42501';
        END IF;

        SELECT roles.* INTO STRICT v_role FROM public.role_assignments AS roles
         WHERE roles.id = p_role_assignment_reference
           AND roles.user_id = p_actor_id
           AND roles.organization_id = p_organization_id
           AND roles.role_code = p_authority_kind
           AND roles.effective_from <= statement_timestamp()
           AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
           AND (roles.terminated_at IS NULL OR roles.terminated_at > statement_timestamp())
         FOR SHARE;
        IF (p_authority_kind = 'owner' AND (v_role.brand_id IS NOT NULL OR v_role.branch_id IS NOT NULL))
           OR (p_authority_kind <> 'owner' AND v_role.branch_id IS DISTINCT FROM p_branch_id) THEN
          RAISE EXCEPTION 'Effective scoped Preparation role is required' USING ERRCODE = '42501';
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
             AND assurances.verified_at <= statement_timestamp()
             AND assurances.expires_at > statement_timestamp()
             AND assurances.invalidated_at IS NULL
           FOR SHARE;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Exact active MFA assurance is required for Preparation execution'
              USING ERRCODE = '42501';
          END IF;
        ELSIF p_assurance_reference IS NOT NULL THEN
          RAISE EXCEPTION 'Staff Preparation execution must not invent MFA provenance'
            USING ERRCODE = '42501';
        END IF;

        IF p_authority_kind = 'owner' THEN
          IF p_employee_reference IS NOT NULL THEN
            RAISE EXCEPTION 'Owner Preparation execution must not invent Workforce provenance'
              USING ERRCODE = '42501';
          END IF;
        ELSE
          PERFORM 1 FROM public.user_employee_links AS links
            JOIN public.employees AS employees
              ON employees.id = links.employee_id AND employees.organization_id = links.organization_id
           WHERE links.user_id = p_actor_id
             AND links.employee_id = p_employee_reference
             AND links.organization_id = p_organization_id
             AND links.effective_from <= statement_timestamp()
             AND (links.effective_until IS NULL OR links.effective_until > statement_timestamp())
             AND (links.terminated_at IS NULL OR links.terminated_at > statement_timestamp())
           FOR SHARE OF links, employees;
          IF NOT FOUND OR NOT EXISTS (
            SELECT 1 FROM public.employee_branch_assignments AS assignments
             WHERE assignments.employee_id = p_employee_reference
               AND assignments.organization_id = p_organization_id
               AND assignments.branch_id = p_branch_id
               AND assignments.effective_from <= statement_timestamp()
               AND (assignments.effective_until IS NULL OR assignments.effective_until > statement_timestamp())
               AND (assignments.terminated_at IS NULL OR assignments.terminated_at > statement_timestamp())
          ) THEN
            RAISE EXCEPTION 'Effective Workforce scope is required for Preparation execution'
              USING ERRCODE = '42501';
          END IF;
        END IF;

        PERFORM 1 FROM public.preparation_tickets AS tickets
         WHERE tickets.id = p_ticket_id
           AND tickets.organization_id = p_organization_id
           AND tickets.branch_id = p_branch_id
         FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Preparation execution Ticket scope is invalid' USING ERRCODE = '42501';
        END IF;
        IF p_item_id IS NOT NULL THEN
          PERFORM 1 FROM public.preparation_items AS items
           WHERE items.id = p_item_id AND items.preparation_ticket_id = p_ticket_id
           FOR UPDATE;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Preparation execution Item scope is invalid' USING ERRCODE = '42501';
          END IF;
        END IF;

        INSERT INTO public.preparation_transition_contexts (
          id, backend_pid, transaction_id, context_kind, operation_type,
          organization_id, branch_id, preparation_ticket_id, preparation_item_id,
          actor_id, session_id, correlation_id, capability, authority_kind,
          role_assignment_reference, employee_reference, assurance_reference,
          idempotency_key, request_fingerprint, before_state, opened_at
        ) VALUES (
          v_context_id, pg_backend_pid(), txid_current(), 'execution', p_operation_type,
          p_organization_id, p_branch_id, p_ticket_id, p_item_id,
          p_actor_id, p_session_id, p_correlation_id, p_capability, p_authority_kind,
          p_role_assignment_reference, p_employee_reference, p_assurance_reference,
          p_idempotency_key, p_request_fingerprint, p_before_state, statement_timestamp()
        );
        RETURN v_context_id;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Preparation execution authorization is required'
          USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.preparation_open_execution_transition(
        varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
        uuid, uuid, uuid, timestamptz, varchar, varchar, jsonb
      ) FROM PUBLIC;
    SQL
  end

  def create_completion_functions!
    execute <<~SQL
      CREATE FUNCTION public.preparation_complete_intake_transition(
        p_context_id uuid,
        p_audit_event_id uuid
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context public.preparation_transition_contexts%ROWTYPE;
        v_ticket public.preparation_tickets%ROWTYPE;
        v_audit_id uuid;
      BEGIN
        SELECT * INTO STRICT v_context FROM public.preparation_transition_contexts
         WHERE id = p_context_id
           AND backend_pid = pg_backend_pid()
           AND transaction_id = txid_current()
           AND context_kind = 'intake'
           AND completed_at IS NULL
         FOR UPDATE;
        IF v_context.source_snapshot_fingerprint IS NULL THEN
          RAISE EXCEPTION 'Preparation intake snapshot fingerprint is required' USING ERRCODE = '42501';
        END IF;
        SELECT * INTO STRICT v_ticket FROM public.preparation_tickets
         WHERE preparation_dispatch_id = v_context.preparation_dispatch_id;
        IF v_ticket.source_snapshot_fingerprint IS DISTINCT FROM v_context.source_snapshot_fingerprint
           OR NOT EXISTS (
             SELECT 1 FROM public.preparation_dispatches AS dispatches
              WHERE dispatches.id = v_context.preparation_dispatch_id
                AND dispatches.order_id = v_ticket.order_id
                AND dispatches.branch_id = v_ticket.branch_id
                AND dispatches.status = 'dispatched'
           )
           OR NOT EXISTS (
             SELECT 1 FROM public.outbox_events AS events
              WHERE events.id = v_context.outbox_event_id
                AND events.aggregate_id = v_context.preparation_dispatch_id
                AND events.status = 'published'
           )
           OR NOT EXISTS (
             SELECT 1 FROM public.preparation_dispatch_attempts AS attempts
              WHERE attempts.id = v_context.dispatch_attempt_id
                AND attempts.lease_token = v_context.lease_token
                AND attempts.status = 'succeeded'
           )
           OR (SELECT count(*) FROM public.preparation_items AS items
                WHERE items.preparation_ticket_id = v_ticket.id) <>
              (SELECT count(*) FROM public.order_items AS source
                WHERE source.order_id = v_ticket.order_id AND source.confirmed_at IS NOT NULL)
           OR EXISTS (
             SELECT 1 FROM public.order_items AS source
              WHERE source.order_id = v_ticket.order_id AND source.confirmed_at IS NOT NULL
                AND NOT EXISTS (
                  SELECT 1 FROM public.preparation_items AS items
                   WHERE items.preparation_ticket_id = v_ticket.id
                     AND items.source_order_item_id = source.id
                     AND items.order_id = source.order_id
                     AND items.product_id = source.product_id
                     AND items.product_name_snapshot = source.product_name_snapshot
                     AND items.variant_id = source.variant_id
                     AND items.variant_name_snapshot = source.variant_name_snapshot
                     AND items.modifier_snapshot = source.modifier_snapshot
                     AND items.source_confirmed_at IS NOT DISTINCT FROM source.confirmed_at
                     AND items.source_price_version_id = source.price_version_id
                     AND items.source_publication_decision_reference = source.publication_decision_reference
                     AND items.source_quote_evidence_fingerprint = source.quote_evidence_fingerprint
                     AND items.quantity = source.quantity
                     AND items.note IS NOT DISTINCT FROM source.note
                )
           ) THEN
          RAISE EXCEPTION 'Exact Preparation intake result is required' USING ERRCODE = '42501';
        END IF;

        IF v_context.ticket_existed_at_open THEN
          IF p_audit_event_id IS NOT NULL THEN
            RAISE EXCEPTION 'Preparation intake replay must not append Audit evidence'
              USING ERRCODE = '42501';
          END IF;
          SELECT public.audit_evidence_find_preparation_system_receipt(
            v_ticket.organization_id, v_ticket.id, v_context.preparation_dispatch_id,
            v_context.outbox_event_id, v_context.source_snapshot_fingerprint
          ) INTO STRICT v_audit_id;
          IF v_audit_id IS NULL THEN
            RAISE EXCEPTION 'Canonical Preparation intake Audit evidence is missing'
              USING ERRCODE = '42501';
          END IF;
          IF NOT public.audit_evidence_preparation_system_receipt_matches(
            v_audit_id, v_ticket.organization_id, v_ticket.id,
            v_context.preparation_dispatch_id, v_context.outbox_event_id,
            v_context.source_snapshot_fingerprint, v_context.transaction_id, false
          ) THEN
            RAISE EXCEPTION 'Canonical Preparation intake Audit evidence is missing'
              USING ERRCODE = '42501';
          END IF;
        ELSIF p_audit_event_id IS NULL
          OR v_context.audit_event_id IS DISTINCT FROM p_audit_event_id
          OR NOT public.audit_evidence_preparation_system_receipt_matches(
          p_audit_event_id, v_ticket.organization_id, v_ticket.id,
          v_context.preparation_dispatch_id, v_context.outbox_event_id,
          v_context.source_snapshot_fingerprint, v_context.transaction_id, false
        ) THEN
          RAISE EXCEPTION 'Current-transaction Preparation intake Audit evidence is required'
            USING ERRCODE = '42501';
        END IF;

        UPDATE public.preparation_transition_contexts
           SET preparation_ticket_id = v_ticket.id,
               organization_id = v_ticket.organization_id,
               branch_id = v_ticket.branch_id,
               audit_event_id = COALESCE(p_audit_event_id, v_audit_id),
               completed_at = statement_timestamp()
         WHERE id = v_context.id;
        RETURN TRUE;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'Exact Preparation intake evidence is required' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.preparation_complete_execution_transition(
        p_context_id uuid,
        p_audit_event_id uuid
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context public.preparation_transition_contexts%ROWTYPE;
        v_receipt public.preparation_execution_receipts%ROWTYPE;
      BEGIN
        SELECT * INTO STRICT v_context FROM public.preparation_transition_contexts
         WHERE id = p_context_id
           AND backend_pid = pg_backend_pid()
           AND transaction_id = txid_current()
           AND context_kind = 'execution'
           AND completed_at IS NULL
         FOR UPDATE;
        SELECT * INTO STRICT v_receipt FROM public.preparation_execution_receipts
         WHERE preparation_ticket_id = v_context.preparation_ticket_id
           AND operation_type = v_context.operation_type
           AND idempotency_key = v_context.idempotency_key;
        IF v_receipt.preparation_item_id IS DISTINCT FROM v_context.preparation_item_id
           OR v_receipt.organization_id IS DISTINCT FROM v_context.organization_id
           OR v_receipt.branch_id IS DISTINCT FROM v_context.branch_id
           OR v_receipt.actor_id IS DISTINCT FROM v_context.actor_id
           OR v_receipt.request_fingerprint IS DISTINCT FROM v_context.request_fingerprint
           OR v_receipt.xmin::text::bigint <> mod(v_context.transaction_id, 4294967296)
           OR NOT EXISTS (
             SELECT 1 FROM public.preparation_tickets AS tickets
              WHERE tickets.id = v_context.preparation_ticket_id
                AND tickets.lock_version = v_receipt.result_ticket_version
                AND tickets.xmin::text::bigint = mod(v_context.transaction_id, 4294967296)
           )
           OR NOT public.audit_evidence_preparation_human_receipt_matches(
             p_audit_event_id, v_context.organization_id, v_context.actor_id,
             v_context.session_id, v_context.correlation_id, v_context.branch_id,
             v_context.preparation_ticket_id, v_context.preparation_item_id,
             v_context.operation_type, v_context.capability, v_context.authority_kind,
             v_context.role_assignment_reference, v_context.employee_reference,
             v_context.assurance_reference, v_context.idempotency_key,
             v_context.before_state, v_receipt.result_snapshot, v_context.transaction_id
           ) THEN
          RAISE EXCEPTION 'Exact Preparation execution receipt and Audit evidence are required'
            USING ERRCODE = '42501';
        END IF;
        UPDATE public.preparation_transition_contexts
           SET audit_event_id = p_audit_event_id, completed_at = statement_timestamp()
         WHERE id = v_context.id;
        RETURN TRUE;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'Exact Preparation execution evidence is required' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE OR REPLACE FUNCTION public.preparation_succeed_dispatch_delivery(
        p_attempt_id uuid,
        p_lease_token uuid,
        p_now timestamptz
      ) RETURNS boolean
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_attempt public.preparation_dispatch_attempts%ROWTYPE;
        v_owner_bypass boolean;
      BEGIN
        SELECT session_user = pg_get_userbyid(tables.relowner)
            OR pg_has_role(session_user, pg_get_userbyid(tables.relowner), 'MEMBER')
          INTO v_owner_bypass
          FROM pg_class AS tables
         WHERE tables.oid = 'public.preparation_dispatch_attempts'::regclass;
        SELECT * INTO STRICT v_attempt FROM public.preparation_dispatch_attempts
         WHERE id = p_attempt_id FOR UPDATE;
        IF v_attempt.status <> 'started'
           OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
           OR v_attempt.lease_expires_at <= p_now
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
           SET status = 'succeeded', completed_at = p_now, updated_at = p_now
         WHERE id = p_attempt_id;
        RETURN TRUE;
      EXCEPTION WHEN no_data_found THEN
        RAISE EXCEPTION 'Preparation dispatch lease is missing' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE OR REPLACE FUNCTION public.preparation_fail_dispatch_delivery(
        p_attempt_id uuid,
        p_lease_token uuid,
        p_classification varchar,
        p_error_code varchar,
        p_failure_reference uuid,
        p_retry_at timestamptz,
        p_now timestamptz
      ) RETURNS boolean
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context_id uuid;
        v_outbox_event_id uuid;
        v_attempt public.preparation_dispatch_attempts%ROWTYPE;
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
        IF v_attempt.status <> 'started'
           OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
           OR p_classification NOT IN ('transient', 'unsupported', 'evidence_integrity', 'permanent')
           OR p_error_code IS NULL OR char_length(btrim(p_error_code)) NOT BETWEEN 1 AND 120
           OR p_failure_reference IS NULL
           OR (p_classification = 'transient') IS DISTINCT FROM (p_retry_at IS NOT NULL) THEN
          RAISE EXCEPTION 'preparation_dispatch_lease_inactive' USING ERRCODE = '42501';
        END IF;
        UPDATE public.preparation_dispatch_attempts
           SET status = 'failed', completed_at = p_now,
               failure_classification = p_classification, error_code = btrim(p_error_code),
               failure_reference = p_failure_reference, updated_at = p_now
         WHERE id = p_attempt_id;
        IF p_classification = 'transient' THEN
          v_context_id := public.gen_random_uuid();
          INSERT INTO public.preparation_delivery_contexts (
            id, backend_pid, transaction_id, outbox_event_id, mutation_kind, opened_at
          ) VALUES (
            v_context_id, pg_backend_pid(), txid_current(), v_outbox_event_id,
            'retry_schedule', statement_timestamp()
          );
          UPDATE public.outbox_events
             SET available_at = p_retry_at, updated_at = p_now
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

      REVOKE ALL ON FUNCTION public.preparation_complete_intake_transition(uuid, uuid) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_complete_execution_transition(uuid, uuid) FROM PUBLIC;
    SQL
  end

  def create_context_completion_trigger!
    execute <<~SQL
      CREATE FUNCTION public.require_preparation_transition_completion()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NOT EXISTS (
          SELECT 1 FROM public.preparation_transition_contexts AS contexts
           WHERE contexts.id = NEW.id
             AND contexts.completed_at IS NOT NULL
             AND contexts.audit_event_id IS NOT NULL
        ) THEN
          RAISE EXCEPTION 'Preparation transition context must be completed in its opening transaction'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_transition_context_completion';
        END IF;
        RETURN NULL;
      END;
      $function$;

      CREATE FUNCTION public.require_preparation_delivery_context_completion()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NOT EXISTS (
          SELECT 1 FROM public.preparation_delivery_contexts AS contexts
           WHERE contexts.id = NEW.id AND contexts.completed_at IS NOT NULL
        ) THEN
          RAISE EXCEPTION 'Preparation delivery context must complete in its opening transaction'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_delivery_context_completion';
        END IF;
        RETURN NULL;
      END;
      $function$;

      CREATE CONSTRAINT TRIGGER preparation_transition_contexts_require_completion
      AFTER INSERT OR UPDATE ON public.preparation_transition_contexts
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.require_preparation_transition_completion();
      CREATE CONSTRAINT TRIGGER preparation_delivery_contexts_require_completion
      AFTER INSERT OR UPDATE ON public.preparation_delivery_contexts
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.require_preparation_delivery_context_completion();
    SQL
  end

  def create_guard_triggers!
    execute <<~SQL
      CREATE FUNCTION public.guard_preparation_runtime_transition()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_owner name;
        v_context public.preparation_transition_contexts%ROWTYPE;
      BEGIN
        SELECT roles.rolname INTO v_owner FROM pg_class AS tables
          JOIN pg_roles AS roles ON roles.oid = tables.relowner
         WHERE tables.oid = TG_RELID;
        IF session_user = v_owner OR pg_has_role(session_user, v_owner, 'MEMBER') THEN
          RETURN NEW;
        END IF;
        IF TG_TABLE_NAME = 'outbox_events' AND TG_OP = 'UPDATE' AND EXISTS (
          SELECT 1 FROM public.preparation_delivery_contexts AS delivery
           WHERE delivery.backend_pid = pg_backend_pid()
             AND delivery.transaction_id = txid_current()
             AND delivery.outbox_event_id = NEW.id
             AND delivery.mutation_kind = 'retry_schedule'
             AND delivery.completed_at IS NULL
        ) THEN
          IF NEW.id IS DISTINCT FROM OLD.id
             OR NEW.event_key IS DISTINCT FROM OLD.event_key
             OR NEW.event_type IS DISTINCT FROM OLD.event_type
             OR NEW.aggregate_type IS DISTINCT FROM OLD.aggregate_type
             OR NEW.aggregate_id IS DISTINCT FROM OLD.aggregate_id
             OR NEW.payload IS DISTINCT FROM OLD.payload
             OR NEW.status IS DISTINCT FROM OLD.status
             OR NEW.delivery_attempts IS DISTINCT FROM OLD.delivery_attempts
             OR NEW.occurred_at IS DISTINCT FROM OLD.occurred_at
             OR NEW.published_at IS DISTINCT FROM OLD.published_at
             OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
            RAISE EXCEPTION 'Preparation retry scheduling may change only availability'
              USING ERRCODE = '42501';
          END IF;
          RETURN NEW;
        END IF;

        SELECT * INTO STRICT v_context FROM public.preparation_transition_contexts
         WHERE backend_pid = pg_backend_pid()
           AND transaction_id = txid_current()
           AND completed_at IS NULL;

        IF TG_TABLE_NAME = 'preparation_tickets' AND TG_OP = 'INSERT' THEN
          IF v_context.context_kind <> 'intake'
             OR NEW.preparation_dispatch_id IS DISTINCT FROM v_context.preparation_dispatch_id
             OR NEW.source_snapshot_fingerprint IS DISTINCT FROM v_context.source_snapshot_fingerprint
             OR NEW.status <> 'queued' THEN
            RAISE EXCEPTION 'Preparation Ticket insert is outside intake context' USING ERRCODE = '42501';
          END IF;
        ELSIF TG_TABLE_NAME = 'preparation_items' AND TG_OP = 'INSERT' THEN
          IF v_context.context_kind <> 'intake'
             OR NOT EXISTS (
               SELECT 1 FROM public.preparation_tickets AS tickets
                WHERE tickets.id = NEW.preparation_ticket_id
                  AND tickets.preparation_dispatch_id = v_context.preparation_dispatch_id
             ) OR NEW.status <> 'queued' THEN
            RAISE EXCEPTION 'Preparation Item insert is outside intake context' USING ERRCODE = '42501';
          END IF;
        ELSIF TG_TABLE_NAME = 'preparation_dispatches' AND TG_OP = 'UPDATE' THEN
          IF v_context.context_kind <> 'intake'
             OR NEW.id IS DISTINCT FROM v_context.preparation_dispatch_id
             OR OLD.status <> 'pending' OR NEW.status <> 'dispatched' THEN
            RAISE EXCEPTION 'Preparation Dispatch update is outside intake context' USING ERRCODE = '42501';
          END IF;
        ELSIF TG_TABLE_NAME = 'outbox_events' AND TG_OP = 'UPDATE' THEN
          IF v_context.context_kind <> 'intake'
             OR NEW.id IS DISTINCT FROM v_context.outbox_event_id
             OR OLD.status <> 'pending' OR NEW.status <> 'published'
             OR NEW.aggregate_id IS DISTINCT FROM v_context.preparation_dispatch_id THEN
            RAISE EXCEPTION 'Preparation Outbox acknowledgement is outside intake context'
              USING ERRCODE = '42501';
          END IF;
        ELSIF TG_TABLE_NAME = 'preparation_tickets' AND TG_OP = 'UPDATE' THEN
          IF v_context.context_kind <> 'execution'
             OR NEW.id IS DISTINCT FROM v_context.preparation_ticket_id
             OR NEW.lock_version <> OLD.lock_version + 1
             OR (v_context.operation_type = 'item_start' AND NOT (
               OLD.status IN ('queued', 'in_progress') AND NEW.status = 'in_progress'
               AND NEW.completed_at IS NULL AND NEW.completed_by_actor_id IS NULL
             ))
             OR (v_context.operation_type = 'item_complete' AND NOT (
               OLD.status = 'in_progress' AND NEW.status = 'in_progress'
             ))
             OR (v_context.operation_type = 'ticket_complete' AND NOT (
               OLD.status = 'in_progress' AND NEW.status = 'completed'
               AND NEW.completed_by_actor_id = v_context.actor_id
             )) THEN
            RAISE EXCEPTION 'Preparation Ticket update is outside execution context'
              USING ERRCODE = '42501';
          END IF;
        ELSIF TG_TABLE_NAME = 'preparation_items' AND TG_OP = 'UPDATE' THEN
          IF v_context.context_kind <> 'execution'
             OR NEW.id IS DISTINCT FROM v_context.preparation_item_id
             OR (v_context.operation_type = 'item_start' AND NOT (
               OLD.status = 'queued' AND NEW.status = 'in_progress'
               AND NEW.started_by_actor_id = v_context.actor_id
             ))
             OR (v_context.operation_type = 'item_complete' AND NOT (
               OLD.status = 'in_progress' AND NEW.status = 'completed'
               AND NEW.completed_by_actor_id = v_context.actor_id
             ))
             OR v_context.operation_type = 'ticket_complete' THEN
            RAISE EXCEPTION 'Preparation Item update is outside execution context'
              USING ERRCODE = '42501';
          END IF;
        ELSIF TG_TABLE_NAME = 'preparation_execution_receipts' AND TG_OP = 'INSERT' THEN
          IF v_context.context_kind <> 'execution'
             OR NEW.preparation_ticket_id IS DISTINCT FROM v_context.preparation_ticket_id
             OR NEW.preparation_item_id IS DISTINCT FROM v_context.preparation_item_id
             OR NEW.operation_type IS DISTINCT FROM v_context.operation_type
             OR NEW.idempotency_key IS DISTINCT FROM v_context.idempotency_key
             OR NEW.request_fingerprint IS DISTINCT FROM v_context.request_fingerprint
             OR NEW.actor_id IS DISTINCT FROM v_context.actor_id THEN
            RAISE EXCEPTION 'Preparation receipt insert is outside execution context'
              USING ERRCODE = '42501';
          END IF;
        ELSE
          RAISE EXCEPTION 'Preparation runtime mutation is not approved' USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Preparation transition context is required' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE TRIGGER preparation_tickets_runtime_transition_guard
      BEFORE INSERT OR UPDATE ON public.preparation_tickets
      FOR EACH ROW EXECUTE FUNCTION public.guard_preparation_runtime_transition();
      CREATE TRIGGER preparation_items_runtime_transition_guard
      BEFORE INSERT OR UPDATE ON public.preparation_items
      FOR EACH ROW EXECUTE FUNCTION public.guard_preparation_runtime_transition();
      CREATE TRIGGER preparation_dispatches_runtime_transition_guard
      BEFORE UPDATE ON public.preparation_dispatches
      FOR EACH ROW EXECUTE FUNCTION public.guard_preparation_runtime_transition();
      CREATE TRIGGER preparation_outbox_runtime_transition_guard
      BEFORE UPDATE ON public.outbox_events
      FOR EACH ROW WHEN (OLD.event_type = 'preparation.dispatch_requested')
      EXECUTE FUNCTION public.guard_preparation_runtime_transition();
      CREATE TRIGGER preparation_execution_receipts_runtime_transition_guard
      BEFORE INSERT ON public.preparation_execution_receipts
      FOR EACH ROW EXECUTE FUNCTION public.guard_preparation_runtime_transition();

      REVOKE ALL ON FUNCTION public.preparation_open_intake_transition(
        uuid, uuid, uuid, uuid
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_bind_intake_snapshot(uuid, varchar) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_complete_intake_transition(uuid, uuid) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_open_execution_transition(
        varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
        uuid, uuid, uuid, timestamptz, varchar, varchar, jsonb
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_complete_execution_transition(uuid, uuid) FROM PUBLIC;
    SQL
  end
end
