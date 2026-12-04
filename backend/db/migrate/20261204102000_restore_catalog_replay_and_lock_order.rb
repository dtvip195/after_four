class RestoreCatalogReplayAndLockOrder < ActiveRecord::Migration[8.1]
  def up
    create_replay_lookup!
    enforce_authorization_lock_order!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Catalog replay proof and the security lock order cannot be removed safely"
  end

  private

  def create_replay_lookup!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.audit_evidence_find_catalog_append_receipt(
        p_organization_id uuid,
        p_target_type varchar,
        p_target_id uuid,
        p_operation varchar,
        p_stable_attempt_key varchar
      ) RETURNS TABLE(
        event_id uuid,
        recorded_at timestamptz,
        registration_id uuid,
        producer_key varchar,
        event_type varchar,
        event_version smallint,
        stable_attempt_key varchar
      )
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT
          events.id,
          events.recorded_at,
          events.registration_id,
          events.producer_key,
          events.event_type,
          events.event_version,
          events.idempotency_key
        FROM public.organization_audit_events AS events
        JOIN public.organization_audit_event_catalog AS registrations
          ON registrations.registration_id = events.registration_id
        WHERE events.organization_id = p_organization_id
          AND events.producer_key = 'catalog.commercial_administration'
          AND events.target_type = p_target_type
          AND events.target_id = p_target_id
          AND events.outcome = 'succeeded'
          AND events.idempotency_key = p_stable_attempt_key
          AND events.metadata->>'operation' = p_operation
          AND events.event_version = 2
          AND registrations.producer_key = events.producer_key
          AND registrations.event_type = events.event_type
          AND registrations.event_version = events.event_version
          AND registrations.target_type = events.target_type
          AND 'succeeded' = ANY(registrations.allowed_outcomes);
      $function$;

      REVOKE ALL ON FUNCTION public.audit_evidence_find_catalog_append_receipt(
        uuid, varchar, uuid, varchar, varchar
      ) FROM PUBLIC;
    SQL
  end

  def enforce_authorization_lock_order!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.catalog_lock_runtime_authorization(p_context_id uuid)
      RETURNS void
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
      BEGIN
        SELECT * INTO STRICT context_record
        FROM public.catalog_runtime_mutation_contexts
        WHERE id = p_context_id
          AND backend_pid = pg_backend_pid()
          AND transaction_id = txid_current()
          AND NOT authorization_locked;

        PERFORM 1
        FROM public.users AS users
        WHERE users.id = context_record.actor_id
          AND users.organization_id = context_record.organization_id
          AND users.status = 'active'
        FOR SHARE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Live locked User authority is required' USING ERRCODE = '42501';
        END IF;

        PERFORM 1
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = context_record.session_id
          AND sessions.user_id = context_record.actor_id
          AND sessions.revoked_at IS NULL
          AND statement_timestamp() < sessions.idle_expires_at
          AND statement_timestamp() < sessions.absolute_expires_at
        FOR SHARE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Live locked Session authority is required' USING ERRCODE = '42501';
        END IF;

        PERFORM 1
        FROM public.role_assignments AS roles
        WHERE roles.id = context_record.role_assignment_reference
          AND roles.user_id = context_record.actor_id
          AND roles.organization_id = context_record.organization_id
          AND roles.role_code = 'owner'
          AND roles.brand_id IS NULL
          AND roles.branch_id IS NULL
          AND roles.effective_from <= statement_timestamp()
          AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
          AND roles.terminated_at IS NULL
        FOR SHARE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Live locked Owner authority is required' USING ERRCODE = '42501';
        END IF;

        PERFORM 1
        FROM public.session_mfa_assurances AS assurances
        WHERE assurances.id = context_record.assurance_reference
          AND assurances.session_id = context_record.session_id
          AND assurances.user_id = context_record.actor_id
          AND assurances.organization_id = context_record.organization_id
          AND assurances.branch_id IS NULL
          AND assurances.action_code = context_record.capability
          AND assurances.verified_at <= statement_timestamp()
          AND assurances.expires_at > statement_timestamp()
          AND assurances.invalidated_at IS NULL
        FOR SHARE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Live locked MFA authority is required' USING ERRCODE = '42501';
        END IF;

        UPDATE public.catalog_runtime_mutation_contexts
        SET authorization_locked = true,
            authorization_checked_at = statement_timestamp()
        WHERE id = context_record.id;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'One exact Catalog authorization context is required'
            USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.catalog_lock_runtime_authorization(uuid) FROM PUBLIC;
    SQL
  end
end
