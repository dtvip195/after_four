class CompletePreparationWorkerAuthority < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    execute <<~SQL
      LOCK TABLE public.preparation_dispatch_attempts IN SHARE ROW EXCLUSIVE MODE;
      LOCK TABLE public.preparation_dispatch_quarantines IN SHARE ROW EXCLUSIVE MODE;
    SQL

    incompatible = select_value(<<~SQL).to_i
      SELECT count(*)
        FROM public.preparation_dispatch_attempts AS attempts
        LEFT JOIN public.preparation_dispatch_quarantines AS quarantines
          ON quarantines.outbox_event_id = attempts.outbox_event_id
       WHERE attempts.status = 'failed'
         AND attempts.error_code <> 'worker_lease_expired'
         AND quarantines.id IS NULL
    SQL
    if incompatible.positive?
      raise ActiveRecord::MigrationError,
        "unquarantined Preparation failure history requires evidence reconciliation"
    end

    create_failure_evidence!
    create_worker_projections!
    replace_failure_function!
    replace_quarantine_function!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Preparation authority evidence and contracted worker access require forward recovery"
  end

  private

  def create_failure_evidence!
    execute <<~SQL
      CREATE TABLE public.preparation_dispatch_failure_evidence (
        id uuid PRIMARY KEY,
        outbox_event_id uuid NOT NULL,
        preparation_dispatch_id uuid,
        dispatch_attempt_id uuid NOT NULL,
        system_invocation_id uuid NOT NULL,
        classification varchar(40) NOT NULL,
        error_code varchar(120) NOT NULL,
        failure_reference uuid NOT NULL,
        source_snapshot_fingerprint varchar(64),
        producer varchar(120) NOT NULL,
        facts jsonb NOT NULL,
        decided_at timestamptz NOT NULL,
        created_at timestamptz NOT NULL,
        CONSTRAINT preparation_failure_evidence_event_fk
          FOREIGN KEY (outbox_event_id) REFERENCES public.outbox_events(id) ON DELETE RESTRICT,
        CONSTRAINT preparation_failure_evidence_dispatch_fk
          FOREIGN KEY (preparation_dispatch_id) REFERENCES public.preparation_dispatches(id)
          ON DELETE RESTRICT,
        CONSTRAINT preparation_failure_evidence_attempt_fk
          FOREIGN KEY (dispatch_attempt_id) REFERENCES public.preparation_dispatch_attempts(id)
          ON DELETE RESTRICT,
        CONSTRAINT preparation_failure_evidence_attempt_unique UNIQUE (dispatch_attempt_id),
        CONSTRAINT preparation_failure_evidence_reference_unique UNIQUE (failure_reference),
        CONSTRAINT preparation_failure_evidence_classification_allowed CHECK (
          classification IN ('transient', 'unsupported', 'permanent', 'evidence_integrity')
        ),
        CONSTRAINT preparation_failure_evidence_fingerprint_format CHECK (
          source_snapshot_fingerprint IS NULL
          OR source_snapshot_fingerprint ~ '^[0-9a-f]{64}$'
        ),
        CONSTRAINT preparation_failure_evidence_producer_exact CHECK (
          producer = 'preparation.dispatch_consumer'
        ),
        CONSTRAINT preparation_failure_evidence_facts_object CHECK (
          jsonb_typeof(facts) = 'object'
        )
      );
      CREATE INDEX index_preparation_failure_evidence_on_event
        ON public.preparation_dispatch_failure_evidence(outbox_event_id, decided_at);
      REVOKE ALL ON TABLE public.preparation_dispatch_failure_evidence FROM PUBLIC;

      CREATE FUNCTION public.protect_preparation_dispatch_failure_evidence()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Preparation dispatch failure evidence is immutable'
          USING ERRCODE = '23514';
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.protect_preparation_dispatch_failure_evidence() FROM PUBLIC;
      CREATE TRIGGER preparation_dispatch_failure_evidence_immutable
      BEFORE UPDATE OR DELETE ON public.preparation_dispatch_failure_evidence
      FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_dispatch_failure_evidence();
    SQL
  end

  def create_worker_projections!
    execute <<~SQL
      CREATE FUNCTION public.preparation_list_dispatch_candidates(
        p_observed_at timestamptz,
        p_limit integer
      ) RETURNS TABLE (
        outbox_event_id uuid,
        event_type varchar,
        aggregate_type varchar,
        dispatch_id uuid,
        outbox_status varchar,
        available_at timestamptz,
        attempt_count bigint,
        attempt_id uuid,
        preparation_dispatch_id uuid,
        attempt_outbox_event_id uuid,
        attempt_number integer,
        idempotency_key varchar,
        system_invocation_id uuid,
        attempt_status varchar,
        started_at timestamptz,
        completed_at timestamptz,
        failure_classification varchar,
        error_code varchar,
        failure_reference uuid,
        lease_expires_at timestamp,
        heartbeat_at timestamp,
        quarantined boolean
      )
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT events.id,
               events.event_type,
               events.aggregate_type,
               events.aggregate_id,
               events.status,
               events.available_at,
               (SELECT count(*) FROM public.preparation_dispatch_attempts AS counted
                 WHERE counted.outbox_event_id = events.id),
               latest.id,
               latest.preparation_dispatch_id,
               latest.outbox_event_id,
               latest.attempt_number,
               latest.idempotency_key,
               latest.system_invocation_id,
               latest.status,
               latest.started_at,
               latest.completed_at,
               latest.failure_classification,
               latest.error_code,
               latest.failure_reference,
               latest.lease_expires_at,
               latest.heartbeat_at,
               quarantine.id IS NOT NULL
          FROM public.outbox_events AS events
          LEFT JOIN LATERAL (
            SELECT attempts.*
              FROM public.preparation_dispatch_attempts AS attempts
             WHERE attempts.outbox_event_id = events.id
             ORDER BY attempts.attempt_number DESC
             LIMIT 1
          ) AS latest ON TRUE
          LEFT JOIN public.preparation_dispatch_quarantines AS quarantine
            ON quarantine.outbox_event_id = events.id
         WHERE events.event_type = 'preparation.dispatch_requested'
           AND events.status = 'pending'
           AND events.available_at <= p_observed_at
         ORDER BY events.available_at, events.id
         LIMIT p_limit;
      $function$;

      CREATE FUNCTION public.preparation_dispatch_attempt_snapshot(
        p_attempt_id uuid,
        p_lease_token uuid
      ) RETURNS TABLE (
        attempt_id uuid,
        preparation_dispatch_id uuid,
        outbox_event_id uuid,
        attempt_number integer,
        idempotency_key varchar,
        system_invocation_id uuid,
        attempt_status varchar,
        started_at timestamptz,
        completed_at timestamptz,
        failure_classification varchar,
        error_code varchar,
        failure_reference uuid,
        lease_expires_at timestamp,
        heartbeat_at timestamp
      )
      LANGUAGE plpgsql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        RETURN QUERY
        SELECT attempts.id,
               attempts.preparation_dispatch_id,
               attempts.outbox_event_id,
               attempts.attempt_number,
               attempts.idempotency_key,
               attempts.system_invocation_id,
               attempts.status,
               attempts.started_at,
               attempts.completed_at,
               attempts.failure_classification,
               attempts.error_code,
               attempts.failure_reference,
               attempts.lease_expires_at,
               attempts.heartbeat_at
          FROM public.preparation_dispatch_attempts AS attempts
         WHERE attempts.id = p_attempt_id
           AND attempts.status = 'started'
           AND attempts.lease_token = p_lease_token
           AND attempts.lease_expires_at > clock_timestamp();
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Preparation dispatch lease is inactive' USING ERRCODE = '42501';
        END IF;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.preparation_list_dispatch_candidates(timestamptz, integer)
        FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_dispatch_attempt_snapshot(uuid, uuid)
        FROM PUBLIC;
    SQL
  end

  def replace_failure_function!
    execute <<~SQL
      DROP FUNCTION public.preparation_fail_dispatch_delivery(
        uuid, uuid, varchar, varchar, uuid
      );
      CREATE FUNCTION public.preparation_fail_dispatch_delivery(
        p_attempt_id uuid,
        p_lease_token uuid,
        p_classification varchar,
        p_error_code varchar,
        p_failure_reference uuid,
        p_source_snapshot_fingerprint varchar
      ) RETURNS boolean
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_context_id uuid;
        v_attempt public.preparation_dispatch_attempts%ROWTYPE;
        v_event public.outbox_events%ROWTYPE;
        v_dispatch public.preparation_dispatches%ROWTYPE;
        v_order public.orders%ROWTYPE;
        v_now timestamptz;
        v_retry_at timestamptz;
        v_error_code varchar := btrim(p_error_code);
        v_supported boolean := false;
        v_source_fingerprint varchar;
        v_facts jsonb;
        v_ticket_facts jsonb;
      BEGIN
        SELECT * INTO STRICT v_attempt
          FROM public.preparation_dispatch_attempts
         WHERE id = p_attempt_id
         FOR UPDATE;
        SELECT * INTO STRICT v_event
          FROM public.outbox_events
         WHERE id = v_attempt.outbox_event_id
         FOR UPDATE;
        SELECT * INTO v_dispatch
          FROM public.preparation_dispatches
         WHERE id = v_attempt.preparation_dispatch_id
         FOR SHARE;
        IF FOUND THEN
          SELECT * INTO v_order
            FROM public.orders
           WHERE id = v_dispatch.order_id
           FOR SHARE;
        END IF;

        v_now := clock_timestamp();
        IF v_attempt.status <> 'started'
           OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
           OR v_attempt.lease_expires_at <= v_now
           OR v_attempt.attempt_number NOT BETWEEN 1 AND 8
           OR p_failure_reference IS NULL
           OR p_classification IS NULL
           OR p_error_code IS NULL
           OR (
             p_source_snapshot_fingerprint IS NOT NULL
             AND p_source_snapshot_fingerprint !~ '^[0-9a-f]{64}$'
           )
           OR char_length(v_error_code) NOT BETWEEN 1 AND 120 THEN
          RAISE EXCEPTION 'preparation_dispatch_lease_inactive' USING ERRCODE = '42501';
        END IF;

        IF p_classification = 'transient' AND v_error_code IN (
          'order_snapshot_unavailable', 'intake_dependency_unavailable',
          'transaction_integrity_failure'
        ) THEN
          v_supported := true;
        ELSIF p_classification = 'permanent' AND v_error_code = 'dispatch_missing' THEN
          v_supported := v_dispatch.id IS NULL;
        ELSIF p_classification = 'unsupported' AND v_error_code = 'order_snapshot_unsupported' THEN
          v_supported := v_order.id IS NOT NULL AND (
            v_order.commercial_schema_version <> 2 OR NOT EXISTS (
              SELECT 1 FROM public.order_items WHERE order_id = v_order.id
            )
          );
        ELSIF p_classification = 'evidence_integrity' THEN
          v_supported := CASE v_error_code
            WHEN 'attempt_identity_inconsistent' THEN
              v_attempt.outbox_event_id IS DISTINCT FROM v_attempt.system_invocation_id
              OR v_attempt.preparation_dispatch_id IS DISTINCT FROM v_event.aggregate_id
            WHEN 'outbox_event_inconsistent' THEN
              v_event.event_type <> 'preparation.dispatch_requested'
              OR v_event.aggregate_type <> 'PreparationDispatch'
              OR v_event.status NOT IN ('pending', 'published')
            WHEN 'outbox_payload_inconsistent' THEN
              v_dispatch.id IS NULL OR v_event.payload IS DISTINCT FROM jsonb_build_object(
                'order_id', v_dispatch.order_id::text,
                'payment_id', v_dispatch.payment_id::text,
                'branch_id', v_dispatch.branch_id::text
              )
            WHEN 'order_snapshot_missing' THEN v_order.id IS NULL
            WHEN 'order_snapshot_scope_inconsistent' THEN
              v_order.id IS NOT NULL AND v_order.branch_id IS DISTINCT FROM v_dispatch.branch_id
            WHEN 'order_snapshot_inconsistent' THEN
              v_order.id IS NOT NULL AND (
                v_order.status <> 'confirmed' OR v_order.confirmed_at IS NULL
                OR v_order.order_number IS NULL OR btrim(v_order.order_number) = ''
              )
            WHEN 'dispatch_not_pending' THEN
              v_dispatch.id IS NOT NULL AND v_dispatch.status <> 'pending'
            WHEN 'existing_ticket_inconsistent' THEN EXISTS (
              SELECT 1 FROM public.preparation_tickets AS tickets
               WHERE tickets.preparation_dispatch_id = v_dispatch.id
                 AND (
                   tickets.order_id IS DISTINCT FROM v_dispatch.order_id
                   OR tickets.branch_id IS DISTINCT FROM v_dispatch.branch_id
                   OR v_dispatch.status <> 'dispatched'
                   OR tickets.source_snapshot_fingerprint IS DISTINCT FROM
                     p_source_snapshot_fingerprint
                   OR tickets.order_number_snapshot IS DISTINCT FROM v_order.order_number
                   OR tickets.organization_id IS DISTINCT FROM (
                     SELECT brands.organization_id
                       FROM public.branches AS branches
                       JOIN public.brands AS brands ON brands.id = branches.brand_id
                      WHERE branches.id = v_dispatch.branch_id
                   )
                   OR (
                     SELECT count(*) FROM public.preparation_items AS preparation_items
                      WHERE preparation_items.preparation_ticket_id = tickets.id
                   ) <> (
                     SELECT count(*) FROM public.order_items AS source_items
                      WHERE source_items.order_id = v_order.id
                   )
                   OR EXISTS (
                     SELECT 1 FROM public.order_items AS source_items
                     LEFT JOIN public.preparation_items AS preparation_items
                       ON preparation_items.preparation_ticket_id = tickets.id
                      AND preparation_items.source_order_item_id = source_items.id
                    WHERE source_items.order_id = v_order.id
                      AND (
                        preparation_items.id IS NULL
                        OR preparation_items.product_id IS DISTINCT FROM source_items.product_id
                        OR preparation_items.product_name_snapshot IS DISTINCT FROM
                          source_items.product_name_snapshot
                        OR preparation_items.variant_id IS DISTINCT FROM source_items.variant_id
                        OR preparation_items.variant_name_snapshot IS DISTINCT FROM
                          source_items.variant_name_snapshot
                        OR preparation_items.modifier_snapshot IS DISTINCT FROM
                          source_items.modifier_snapshot
                        OR preparation_items.source_confirmed_at IS DISTINCT FROM
                          (source_items.confirmed_at AT TIME ZONE 'UTC')
                        OR preparation_items.quantity IS DISTINCT FROM source_items.quantity
                        OR preparation_items.note IS DISTINCT FROM source_items.note
                        OR preparation_items.source_price_version_id IS DISTINCT FROM
                          source_items.price_version_id
                        OR preparation_items.source_publication_decision_reference IS DISTINCT FROM
                          source_items.publication_decision_reference
                        OR preparation_items.source_quote_evidence_fingerprint IS DISTINCT FROM
                          source_items.quote_evidence_fingerprint
                      )
                   )
                 )
            )
            ELSE false
          END;
        END IF;
        IF NOT v_supported THEN
          RAISE EXCEPTION 'Preparation failure lacks matching persisted evidence'
            USING ERRCODE = '42501';
        END IF;

        IF v_error_code IN (
          'order_snapshot_scope_inconsistent', 'dispatch_not_pending',
          'existing_ticket_inconsistent'
        ) AND p_source_snapshot_fingerprint IS NULL THEN
          RAISE EXCEPTION 'Available source fingerprint is required for terminal evidence'
            USING ERRCODE = '42501';
        END IF;
        v_source_fingerprint := p_source_snapshot_fingerprint;

        SELECT jsonb_build_object(
          'ticket_id', tickets.id,
          'ticket_order_id', tickets.order_id,
          'ticket_organization_id', tickets.organization_id,
          'ticket_branch_id', tickets.branch_id,
          'ticket_status', tickets.status,
          'ticket_source_snapshot_fingerprint', tickets.source_snapshot_fingerprint,
          'ticket_item_count', (
            SELECT count(*) FROM public.preparation_items AS items
             WHERE items.preparation_ticket_id = tickets.id
          )
        ) INTO v_ticket_facts
          FROM public.preparation_tickets AS tickets
         WHERE tickets.preparation_dispatch_id = v_dispatch.id
         ORDER BY tickets.created_at, tickets.id
         LIMIT 1;

        v_facts := jsonb_build_object(
          'event_id', v_event.id,
          'event_type', v_event.event_type,
          'aggregate_type', v_event.aggregate_type,
          'aggregate_id', v_event.aggregate_id,
          'event_status', v_event.status,
          'event_payload', v_event.payload,
          'payload_digest', encode(sha256(convert_to(v_event.payload::text, 'UTF8')), 'hex'),
          'dispatch_id', v_dispatch.id,
          'dispatch_status', v_dispatch.status,
          'dispatch_order_id', v_dispatch.order_id,
          'dispatch_payment_id', v_dispatch.payment_id,
          'dispatch_branch_id', v_dispatch.branch_id,
          'expected_event_payload', CASE WHEN v_dispatch.id IS NULL THEN NULL ELSE jsonb_build_object(
            'order_id', v_dispatch.order_id::text,
            'payment_id', v_dispatch.payment_id::text,
            'branch_id', v_dispatch.branch_id::text
          ) END,
          'order_id', v_order.id,
          'order_status', v_order.status,
          'order_branch_id', v_order.branch_id,
          'order_commercial_schema_version', v_order.commercial_schema_version,
          'order_item_count', CASE WHEN v_order.id IS NULL THEN NULL ELSE (
            SELECT count(*) FROM public.order_items AS items WHERE items.order_id = v_order.id
          ) END,
          'ticket', v_ticket_facts,
          'attempt_number', v_attempt.attempt_number
        );
        INSERT INTO public.preparation_dispatch_failure_evidence (
          id, outbox_event_id, preparation_dispatch_id, dispatch_attempt_id,
          system_invocation_id, classification, error_code, failure_reference,
          source_snapshot_fingerprint, producer, facts, decided_at, created_at
        ) VALUES (
          public.gen_random_uuid(), v_event.id, v_dispatch.id, v_attempt.id,
          v_attempt.system_invocation_id, p_classification, v_error_code,
          p_failure_reference, v_source_fingerprint, 'preparation.dispatch_consumer',
          v_facts, v_now, v_now
        );

        UPDATE public.preparation_dispatch_attempts
           SET status = 'failed', completed_at = v_now,
               failure_classification = p_classification, error_code = v_error_code,
               failure_reference = p_failure_reference, updated_at = v_now
         WHERE id = p_attempt_id;
        IF p_classification = 'transient' THEN
          v_retry_at := v_now + make_interval(secs => CASE v_attempt.attempt_number
            WHEN 1 THEN 5 WHEN 2 THEN 15 WHEN 3 THEN 45 WHEN 4 THEN 120
            WHEN 5 THEN 300 WHEN 6 THEN 600 WHEN 7 THEN 1200 ELSE 1800 END);
          v_context_id := public.gen_random_uuid();
          INSERT INTO public.preparation_delivery_contexts (
            id, backend_pid, transaction_id, outbox_event_id, mutation_kind, opened_at
          ) VALUES (
            v_context_id, pg_backend_pid(), txid_current(), v_event.id,
            'retry_schedule', statement_timestamp()
          );
          UPDATE public.outbox_events
             SET available_at = v_retry_at, updated_at = v_now
           WHERE id = v_event.id AND status = 'pending';
          UPDATE public.preparation_delivery_contexts
             SET completed_at = statement_timestamp()
           WHERE id = v_context_id;
        END IF;
        RETURN TRUE;
      EXCEPTION WHEN no_data_found THEN
        RAISE EXCEPTION 'preparation_dispatch_lease_missing' USING ERRCODE = '42501';
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.preparation_fail_dispatch_delivery(
        uuid, uuid, varchar, varchar, uuid, varchar
      ) FROM PUBLIC;
    SQL
  end

  def replace_quarantine_function!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.preparation_quarantine_dispatch_event(
        p_outbox_event_id uuid
      ) RETURNS uuid
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_event public.outbox_events%ROWTYPE;
        v_latest public.preparation_dispatch_attempts%ROWTYPE;
        v_attempt_count integer;
        v_admitted_count integer;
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
          SELECT count(*)::integer INTO v_admitted_count
            FROM public.preparation_dispatch_attempts AS attempts
           WHERE attempts.outbox_event_id = v_event.id
             AND attempts.status = 'failed'
             AND (
               attempts.error_code = 'worker_lease_expired'
               OR EXISTS (
                 SELECT 1 FROM public.preparation_dispatch_failure_evidence AS evidence
                  WHERE evidence.dispatch_attempt_id = attempts.id
                    AND evidence.outbox_event_id = attempts.outbox_event_id
                    AND evidence.classification = attempts.failure_classification
                    AND evidence.error_code = attempts.error_code
                    AND evidence.failure_reference = attempts.failure_reference
               )
             );
          SELECT * INTO v_latest
            FROM public.preparation_dispatch_attempts
           WHERE outbox_event_id = v_event.id
           ORDER BY attempt_number DESC
           LIMIT 1
           FOR UPDATE;
          IF NOT FOUND OR v_latest.status <> 'failed' THEN
            RAISE EXCEPTION 'preparation_dispatch_quarantine_ineligible' USING ERRCODE = '42501';
          END IF;
          IF v_attempt_count >= 8 AND v_admitted_count = v_attempt_count THEN
            v_reason_code := 'retry_budget_exhausted';
          ELSIF v_latest.failure_classification IN (
            'unsupported', 'evidence_integrity', 'permanent'
          ) AND EXISTS (
            SELECT 1 FROM public.preparation_dispatch_failure_evidence AS evidence
             WHERE evidence.dispatch_attempt_id = v_latest.id
               AND evidence.outbox_event_id = v_event.id
               AND evidence.classification = v_latest.failure_classification
               AND evidence.error_code = v_latest.error_code
               AND evidence.failure_reference = v_latest.failure_reference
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
      REVOKE ALL ON FUNCTION public.preparation_quarantine_dispatch_event(uuid) FROM PUBLIC;
    SQL
  end
end
