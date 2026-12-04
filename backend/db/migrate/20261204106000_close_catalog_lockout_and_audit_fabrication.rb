class CloseCatalogLockoutAndAuditFabrication < ActiveRecord::Migration[8.1]
  def up
    enforce_active_lockout_everywhere!
    create_catalog_audit_insert_guard!
    trust_trigger_bound_receipt_identity!
    create_catalog_specific_append!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Catalog lockout and transaction-bound Audit protections cannot be removed safely"
  end

  private

  def enforce_active_lockout_everywhere!
    execute <<~SQL
      DO $migration$
      DECLARE
        signature regprocedure;
        definition text;
        old_predicate constant text := $old$AND users.status = 'active'$old$;
        new_predicate constant text := $new$AND users.status = 'active'
            AND (users.locked_at IS NULL
              OR users.locked_at <= statement_timestamp() - interval '15 minutes')$new$;
      BEGIN
        FOREACH signature IN ARRAY ARRAY[
          'public.catalog_open_runtime_mutation(varchar,varchar,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid,varchar)'::regprocedure,
          'public.catalog_lock_runtime_authorization(uuid)'::regprocedure,
          'public.catalog_runtime_authorization_is_current(uuid)'::regprocedure
        ] LOOP
          definition := pg_get_functiondef(signature);
          IF position(old_predicate IN definition) = 0 THEN
            RAISE EXCEPTION 'Expected active User predicate was not found in %', signature;
          END IF;
          EXECUTE replace(definition, old_predicate, new_predicate);
        END LOOP;
      END;
      $migration$;

      REVOKE ALL ON FUNCTION public.catalog_open_runtime_mutation(
        varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.catalog_lock_runtime_authorization(uuid) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.catalog_runtime_authorization_is_current(uuid) FROM PUBLIC;
    SQL
  end

  def create_catalog_audit_insert_guard!
    execute <<~SQL
      CREATE FUNCTION public.catalog_validate_runtime_audit_insert()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner varchar;
        context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
        pending_record public.catalog_runtime_pending_audits%ROWTYPE;
      BEGIN
        IF NEW.producer_key <> 'catalog.commercial_administration' OR NEW.event_version <> 2 THEN
          RETURN NEW;
        END IF;

        SELECT roles.rolname INTO table_owner
        FROM pg_class AS tables
        JOIN pg_roles AS roles ON roles.oid = tables.relowner
        WHERE tables.oid = TG_RELID;
        IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
          RETURN NEW;
        END IF;

        SELECT * INTO STRICT context_record
        FROM public.catalog_runtime_mutation_contexts
        WHERE id = NEW.id
          AND backend_pid = pg_backend_pid()
          AND transaction_id = txid_current();
        SELECT * INTO STRICT pending_record
        FROM public.catalog_runtime_pending_audits
        WHERE context_id = context_record.id
          AND transaction_id = context_record.transaction_id
          AND row_count > 0
          AND NOT audited
          AND event_id IS NULL;

        IF NOT public.catalog_runtime_authorization_is_current(context_record.id)
          OR NEW.organization_id IS DISTINCT FROM context_record.organization_id
          OR NEW.actor_user_id IS DISTINCT FROM context_record.actor_id
          OR NEW.actor_session_id IS DISTINCT FROM context_record.session_id
          OR NEW.correlation_id IS DISTINCT FROM context_record.correlation_id
          OR NEW.causation_id IS NOT NULL
          OR NEW.target_type IS DISTINCT FROM pending_record.target_type
          OR NEW.target_id IS DISTINCT FROM pending_record.target_id
          OR NEW.registration_id IS DISTINCT FROM pending_record.registration_id
          OR NEW.producer_key IS DISTINCT FROM pending_record.producer_key
          OR NEW.event_type IS DISTINCT FROM pending_record.event_type
          OR NEW.event_version IS DISTINCT FROM pending_record.event_version
          OR NEW.idempotency_key IS DISTINCT FROM pending_record.stable_attempt_key
          OR NEW.outcome IS DISTINCT FROM pending_record.outcome
          OR NEW.metadata->>'operation' IS DISTINCT FROM pending_record.operation
          OR NEW.metadata->>'brand_reference' IS DISTINCT FROM context_record.brand_id::text
          OR NEW.metadata->>'branch_reference' IS DISTINCT FROM
            COALESCE(context_record.branch_id::text, 'none')
          OR NEW.metadata->>'capability' IS DISTINCT FROM context_record.capability
          OR NEW.metadata->>'assurance_reference' IS DISTINCT FROM
            context_record.assurance_reference::text
          OR NEW.metadata->>'role_assignment_reference' IS DISTINCT FROM
            context_record.role_assignment_reference::text
          OR NEW.metadata->>'mutation_attempt_id' IS DISTINCT FROM context_record.id::text
          OR NEW.metadata->>'before_state' IS DISTINCT FROM pending_record.before_state::text
          OR NEW.metadata->>'before_state_digest' IS DISTINCT FROM pending_record.before_state_digest
          OR NEW.metadata->>'after_state' IS DISTINCT FROM pending_record.after_state::text
          OR NEW.metadata->>'after_state_digest' IS DISTINCT FROM pending_record.after_state_digest THEN
          RAISE EXCEPTION 'Catalog Audit event must match exact current-transaction mutation evidence'
            USING ERRCODE = '42501';
        END IF;
        UPDATE public.catalog_runtime_pending_audits
        SET event_id = NEW.id
        WHERE id = pending_record.id AND event_id IS NULL AND NOT audited;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Catalog Audit evidence can be bound to one event only'
            USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'Catalog Audit event requires one exact current-transaction mutation context'
            USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.catalog_validate_runtime_audit_insert() FROM PUBLIC;
      CREATE TRIGGER organization_audit_events_catalog_runtime_exact
      BEFORE INSERT ON public.organization_audit_events
      FOR EACH ROW EXECUTE FUNCTION public.catalog_validate_runtime_audit_insert();
    SQL
  end

  def trust_trigger_bound_receipt_identity!
    execute <<~SQL
      DO $migration$
      DECLARE
        definition text;
        old_predicate constant text := $old$      AND events.xmin::text::bigint = mod(p_transaction_id, 4294967296)$old$;
      BEGIN
        definition := pg_get_functiondef(
          'public.audit_evidence_catalog_receipt_matches(uuid,uuid,uuid,uuid,uuid,varchar,uuid,varchar,varchar,uuid,uuid,uuid,varchar,varchar,smallint,varchar,varchar,uuid,varchar,varchar,varchar,varchar,bigint)'::regprocedure
        );
        IF position(old_predicate IN definition) = 0 THEN
          RAISE EXCEPTION 'Expected xmin Catalog receipt predicate was not found';
        END IF;
        EXECUTE replace(definition, old_predicate, '');
      END;
      $migration$;
      REVOKE ALL ON FUNCTION public.audit_evidence_catalog_receipt_matches(
        uuid, uuid, uuid, uuid, uuid, varchar, uuid, varchar, varchar, uuid, uuid,
        uuid, varchar, varchar, smallint, varchar, varchar, uuid, varchar, varchar,
        varchar, varchar, bigint
      ) FROM PUBLIC;
    SQL
  end

  def create_catalog_specific_append!
    execute <<~SQL
      CREATE FUNCTION public.catalog_append_runtime_audit(
        p_context_id uuid,
        p_reason varchar
      ) RETURNS TABLE(
        event_id uuid,
        recorded_at timestamptz,
        disposition varchar,
        registration_id uuid,
        producer_key varchar,
        event_type varchar,
        event_version smallint,
        stable_attempt_key varchar
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
        pending_record public.catalog_runtime_pending_audits%ROWTYPE;
      BEGIN
        IF p_reason IS NULL OR length(p_reason) NOT BETWEEN 1 AND 500 THEN
          RAISE EXCEPTION 'Catalog Audit reason is invalid' USING ERRCODE = '22023';
        END IF;
        SELECT * INTO STRICT context_record
        FROM public.catalog_runtime_mutation_contexts
        WHERE id = p_context_id
          AND backend_pid = pg_backend_pid()
          AND transaction_id = txid_current();
        SELECT pending.* INTO STRICT pending_record
        FROM public.catalog_runtime_pending_audits AS pending
        WHERE pending.context_id = context_record.id
          AND pending.transaction_id = context_record.transaction_id
          AND pending.row_count > 0
          AND pending.registration_id IS NOT NULL
          AND pending.stable_attempt_key IS NOT NULL
          AND pending.before_state_digest IS NOT NULL
          AND pending.after_state_digest IS NOT NULL
          AND NOT pending.audited
          AND pending.event_id IS NULL;
        IF NOT public.catalog_runtime_authorization_is_current(context_record.id) THEN
          RAISE EXCEPTION 'Catalog runtime authorization is stale' USING ERRCODE = '42501';
        END IF;

        RETURN QUERY
        SELECT
          appended.event_id,
          appended.recorded_at,
          appended.disposition,
          pending_record.registration_id,
          pending_record.producer_key,
          pending_record.event_type,
          pending_record.event_version,
          pending_record.stable_attempt_key
        FROM public.audit_evidence_append_organization_event(
          context_record.id,
          context_record.organization_id,
          pending_record.registration_id,
          'security_critical'::varchar,
          pending_record.producer_key,
          pending_record.stable_attempt_key,
          pending_record.event_type,
          pending_record.event_version,
          context_record.opened_at,
          context_record.actor_id,
          context_record.session_id,
          context_record.correlation_id,
          NULL::uuid,
          pending_record.target_type,
          pending_record.target_id,
          pending_record.outcome,
          jsonb_build_object(
            'operation', pending_record.operation,
            'brand_reference', context_record.brand_id::text,
            'branch_reference', COALESCE(context_record.branch_id::text, 'none'),
            'capability', context_record.capability,
            'assurance_reference', context_record.assurance_reference::text,
            'role_assignment_reference', context_record.role_assignment_reference::text,
            'mutation_attempt_id', context_record.id::text,
            'before_state', pending_record.before_state::text,
            'before_state_digest', pending_record.before_state_digest,
            'after_state', pending_record.after_state::text,
            'after_state_digest', pending_record.after_state_digest,
            'reason', p_reason
          )
        ) AS appended;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'Catalog Audit append requires one exact pending mutation'
            USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.catalog_append_runtime_audit(uuid, varchar) FROM PUBLIC;
    SQL
  end
end
