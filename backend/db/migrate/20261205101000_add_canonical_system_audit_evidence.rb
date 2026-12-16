require Rails.root.join(
  "app/contexts/platform/audit_evidence/infrastructure/preparation_ticket_registrations"
)

class AddCanonicalSystemAuditEvidence < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      LOCK TABLE public.organization_audit_event_catalog,
        public.organization_audit_events IN SHARE ROW EXCLUSIVE MODE;

      ALTER TABLE public.organization_audit_event_catalog
        DROP CONSTRAINT organization_audit_event_catalog_actor_allowed,
        DROP CONSTRAINT organization_audit_event_catalog_system_shape,
        DROP CONSTRAINT organization_audit_event_catalog_modes_allowed;
      ALTER TABLE public.organization_audit_event_catalog
        ADD CONSTRAINT organization_audit_event_catalog_actor_allowed
          CHECK (actor_type IN ('human', 'system')),
        ADD CONSTRAINT organization_audit_event_catalog_system_shape CHECK (
          (actor_type = 'human' AND system_producer_key IS NULL
            AND system_producer_version IS NULL AND system_invocation_mode = 'forbidden')
          OR
          (actor_type = 'system' AND system_producer_key IS NOT NULL
            AND system_producer_key COLLATE "C" ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
            AND system_producer_version > 0 AND system_invocation_mode = 'required'
            AND session_reference_mode = 'forbidden')
        ),
        ADD CONSTRAINT organization_audit_event_catalog_modes_allowed CHECK (
          session_reference_mode IN ('forbidden', 'optional', 'required')
          AND target_reference_mode IN ('forbidden', 'optional', 'required')
          AND correlation_mode IN ('forbidden', 'optional', 'required')
          AND causation_mode IN ('forbidden', 'optional', 'required')
          AND idempotency_mode = 'required'
          AND system_invocation_mode IN ('forbidden', 'required')
        );

      ALTER TABLE public.organization_audit_events
        DROP CONSTRAINT organization_audit_events_actor_shape;
      ALTER TABLE public.organization_audit_events
        ADD CONSTRAINT organization_audit_events_actor_shape CHECK (
          (actor_type = 'human' AND actor_user_id IS NOT NULL
            AND system_producer_key IS NULL AND system_producer_version IS NULL
            AND system_invocation_id IS NULL)
          OR
          (actor_type = 'system' AND actor_user_id IS NULL AND actor_session_id IS NULL
            AND system_producer_key IS NOT NULL
            AND system_producer_key COLLATE "C" ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
            AND system_producer_version > 0 AND system_invocation_id IS NOT NULL)
        );
    SQL

    execute Platform::AuditEvidence::Infrastructure::PreparationTicketRegistrations
      .system_catalog_insert_sql(catalog_table: "public.organization_audit_event_catalog")
    execute system_append_function_sql
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "canonical system Audit Evidence and its immutable registration cannot be removed"
  end

  private

  def system_append_function_sql
    <<~SQL
      CREATE FUNCTION public.audit_evidence_append_system_organization_event(
        p_event_id uuid, p_organization_id uuid, p_registration_id uuid,
        p_registration_failure_class varchar, p_producer_key varchar, p_stable_attempt_key varchar,
        p_event_type varchar, p_event_version smallint, p_occurred_at timestamptz,
        p_system_producer_key varchar, p_system_producer_version smallint,
        p_system_invocation_id uuid, p_correlation_id uuid, p_causation_id uuid,
        p_target_type varchar, p_target_id uuid, p_outcome varchar, p_metadata jsonb
      )
      RETURNS TABLE(event_id uuid, recorded_at timestamptz, disposition varchar)
      LANGUAGE plpgsql SECURITY DEFINER VOLATILE PARALLEL UNSAFE
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_catalog public.organization_audit_event_catalog%ROWTYPE;
        v_existing public.organization_audit_events%ROWTYPE;
        v_inserted_id uuid;
        v_inserted_recorded_at timestamptz;
        v_metadata_keys text[];
      BEGIN
        IF pg_catalog.current_setting('server_encoding') COLLATE "C" IS DISTINCT FROM 'UTF8' COLLATE "C"
           OR pg_catalog.current_setting('client_encoding') COLLATE "C" IS DISTINCT FROM 'UTF8' COLLATE "C" THEN
          RAISE EXCEPTION USING ERRCODE = 'AUE02', MESSAGE = 'organization audit encoding invariant failed';
        END IF;

        IF p_event_id IS NULL OR p_organization_id IS NULL OR p_registration_id IS NULL
           OR p_registration_failure_class IS NULL OR char_length(p_registration_failure_class) > 40
           OR p_registration_failure_class COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
           OR p_producer_key IS NULL OR char_length(p_producer_key) > 100
           OR p_producer_key COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
           OR p_stable_attempt_key IS NULL OR char_length(p_stable_attempt_key) > 255
           OR p_stable_attempt_key COLLATE "C" !~ '^[A-Za-z0-9][A-Za-z0-9._:/-]*$'
           OR p_event_type IS NULL OR char_length(p_event_type) > 160
           OR p_event_type COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
           OR p_event_version IS NULL OR p_event_version <= 0
           OR p_occurred_at IS NULL OR NOT isfinite(p_occurred_at)
           OR p_system_producer_key IS NULL OR char_length(p_system_producer_key) > 120
           OR p_system_producer_key COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
           OR p_system_producer_version IS NULL OR p_system_producer_version <= 0
           OR p_system_invocation_id IS NULL
           OR p_outcome IS NULL OR char_length(p_outcome) > 24
           OR p_outcome COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
           OR p_metadata IS NULL THEN
          RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid system organization audit append request';
        END IF;

        SELECT c.* INTO v_catalog FROM public.organization_audit_event_catalog AS c
         WHERE c.registration_id = p_registration_id
           AND c.failure_class = p_registration_failure_class COLLATE "C"
           AND c.producer_key = p_producer_key COLLATE "C"
           AND c.event_type = p_event_type COLLATE "C"
           AND c.event_version = p_event_version;
        IF NOT FOUND THEN
          RAISE EXCEPTION USING ERRCODE = 'AUE01', MESSAGE = 'organization audit event is not approved';
        END IF;

        IF public.audit_evidence_outcomes_well_formed(v_catalog.allowed_outcomes::text[]) IS DISTINCT FROM TRUE
           OR public.audit_evidence_metadata_keys_well_formed(v_catalog.allowed_metadata_keys::text[]) IS DISTINCT FROM TRUE
           OR public.audit_evidence_metadata_keys_well_formed(v_catalog.required_metadata_keys::text[]) IS DISTINCT FROM TRUE
           OR NOT (v_catalog.required_metadata_keys::text[] COLLATE "C" <@ v_catalog.allowed_metadata_keys::text[] COLLATE "C") THEN
          RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit catalog projection';
        END IF;

        IF v_catalog.actor_type COLLATE "C" <> 'system' COLLATE "C"
           OR v_catalog.session_reference_mode COLLATE "C" <> 'forbidden' COLLATE "C"
           OR v_catalog.system_invocation_mode COLLATE "C" <> 'required' COLLATE "C"
           OR v_catalog.idempotency_mode COLLATE "C" <> 'required' COLLATE "C"
           OR v_catalog.system_producer_key COLLATE "C" IS DISTINCT FROM p_system_producer_key COLLATE "C"
           OR v_catalog.system_producer_version IS DISTINCT FROM p_system_producer_version THEN
          RAISE EXCEPTION USING ERRCODE = 'AUE01', MESSAGE = 'organization audit system producer is not approved';
        END IF;

        IF (v_catalog.target_reference_mode = 'forbidden' AND (p_target_type IS NOT NULL OR p_target_id IS NOT NULL))
           OR (v_catalog.target_reference_mode = 'required' AND (p_target_type IS NULL OR p_target_id IS NULL))
           OR (v_catalog.target_reference_mode = 'optional' AND ((p_target_type IS NULL) <> (p_target_id IS NULL)))
           OR (p_target_type IS NOT NULL AND (char_length(p_target_type) > 120
             OR p_target_type COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
             OR p_target_type COLLATE "C" IS DISTINCT FROM v_catalog.target_type COLLATE "C")) THEN
          RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit target reference';
        END IF;
        IF (v_catalog.correlation_mode = 'forbidden' AND p_correlation_id IS NOT NULL)
           OR (v_catalog.correlation_mode = 'required' AND p_correlation_id IS NULL)
           OR (v_catalog.causation_mode = 'forbidden' AND p_causation_id IS NOT NULL)
           OR (v_catalog.causation_mode = 'required' AND p_causation_id IS NULL) THEN
          RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit trace reference';
        END IF;
        IF (p_outcome COLLATE "C" = ANY (v_catalog.allowed_outcomes COLLATE "C")) IS DISTINCT FROM TRUE THEN
          RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit outcome';
        END IF;
        IF jsonb_typeof(p_metadata) COLLATE "C" <> 'object' COLLATE "C"
           OR pg_column_size(p_metadata) > v_catalog.metadata_max_bytes THEN
          RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit metadata';
        END IF;
        SELECT COALESCE(array_agg(k ORDER BY k COLLATE "C"), ARRAY[]::text[])
          INTO v_metadata_keys FROM jsonb_object_keys(p_metadata) AS keys(k);
        IF NOT (v_metadata_keys COLLATE "C" <@ v_catalog.allowed_metadata_keys::text[] COLLATE "C")
           OR NOT (v_catalog.required_metadata_keys::text[] COLLATE "C" <@ v_metadata_keys COLLATE "C")
           OR EXISTS (SELECT 1 FROM jsonb_each(p_metadata) AS entry(k, value)
                       WHERE jsonb_typeof(entry.value) COLLATE "C"
                             NOT IN ('string' COLLATE "C", 'number' COLLATE "C", 'boolean' COLLATE "C")) THEN
          RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit metadata';
        END IF;

        INSERT INTO public.organization_audit_events (
          id, organization_id, registration_id, producer_key, event_type, event_version,
          occurred_at, actor_type, actor_user_id, actor_session_id, system_producer_key,
          system_producer_version, system_invocation_id, correlation_id, causation_id,
          target_type, target_id, outcome, idempotency_key, metadata
        ) VALUES (
          p_event_id, p_organization_id, p_registration_id, p_producer_key, p_event_type,
          p_event_version, p_occurred_at, 'system', NULL, NULL, p_system_producer_key,
          p_system_producer_version, p_system_invocation_id, p_correlation_id, p_causation_id,
          p_target_type, p_target_id, p_outcome, p_stable_attempt_key, p_metadata
        ) ON CONFLICT ON CONSTRAINT organization_audit_events_attempt_identity_unique DO NOTHING
        RETURNING id, organization_audit_events.recorded_at
          INTO v_inserted_id, v_inserted_recorded_at;

        IF v_inserted_id IS NOT NULL THEN
          RETURN QUERY SELECT v_inserted_id, v_inserted_recorded_at,
            'inserted_in_current_transaction'::varchar;
          RETURN;
        END IF;

        SELECT e.* INTO STRICT v_existing FROM public.organization_audit_events AS e
         WHERE e.organization_id = p_organization_id
           AND e.producer_key = p_producer_key COLLATE "C"
           AND e.idempotency_key = p_stable_attempt_key COLLATE "C";
        IF v_existing.event_type COLLATE "C" IS NOT DISTINCT FROM p_event_type COLLATE "C"
           AND v_existing.registration_id IS NOT DISTINCT FROM p_registration_id
           AND v_existing.event_version IS NOT DISTINCT FROM p_event_version
           AND v_existing.occurred_at IS NOT DISTINCT FROM p_occurred_at
           AND v_existing.actor_type COLLATE "C" = 'system' COLLATE "C"
           AND v_existing.actor_user_id IS NULL AND v_existing.actor_session_id IS NULL
           AND v_existing.system_producer_key COLLATE "C" IS NOT DISTINCT FROM p_system_producer_key COLLATE "C"
           AND v_existing.system_producer_version IS NOT DISTINCT FROM p_system_producer_version
           AND v_existing.system_invocation_id IS NOT DISTINCT FROM p_system_invocation_id
           AND v_existing.correlation_id IS NOT DISTINCT FROM p_correlation_id
           AND v_existing.causation_id IS NOT DISTINCT FROM p_causation_id
           AND v_existing.target_type COLLATE "C" IS NOT DISTINCT FROM p_target_type COLLATE "C"
           AND v_existing.target_id IS NOT DISTINCT FROM p_target_id
           AND v_existing.outcome COLLATE "C" IS NOT DISTINCT FROM p_outcome COLLATE "C"
           AND v_existing.metadata IS NOT DISTINCT FROM p_metadata THEN
          RETURN QUERY SELECT v_existing.id, v_existing.recorded_at,
            'matched_existing_in_current_snapshot'::varchar;
          RETURN;
        END IF;
        RAISE EXCEPTION USING ERRCODE = '23505', MESSAGE = 'organization audit replay conflict',
          CONSTRAINT = 'organization_audit_events_attempt_identity_unique';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.audit_evidence_append_system_organization_event(
        uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint, timestamptz,
        varchar, smallint, uuid, uuid, uuid, varchar, uuid, varchar, jsonb
      ) FROM PUBLIC;
    SQL
  end
end
