class CreateAuditEvidenceCatalogReceiptBoundary < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      CREATE FUNCTION public.audit_evidence_catalog_receipt_matches(
        p_event_id uuid,
        p_organization_id uuid,
        p_actor_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_target_type varchar,
        p_target_id uuid,
        p_operation varchar,
        p_capability varchar,
        p_assurance_reference uuid,
        p_role_assignment_reference uuid
      ) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT EXISTS (
          SELECT 1
          FROM public.organization_audit_events AS events
          WHERE events.id = p_event_id
            AND events.organization_id = p_organization_id
            AND events.actor_user_id = p_actor_id
            AND events.actor_session_id = p_session_id
            AND events.correlation_id = p_correlation_id
            AND events.target_type = p_target_type
            AND events.target_id = p_target_id
            AND events.metadata->>'operation' = p_operation
            AND events.metadata->>'capability' = p_capability
            AND events.metadata->>'assurance_reference' = p_assurance_reference::text
            AND events.metadata->>'role_assignment_reference' = p_role_assignment_reference::text
        );
      $function$;

      CREATE OR REPLACE FUNCTION public.catalog_complete_runtime_mutation(
        p_context_id uuid,
        p_event_id uuid
      ) RETURNS void
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
        pending_record public.catalog_runtime_pending_audits%ROWTYPE;
      BEGIN
        SELECT * INTO STRICT context_record
        FROM public.catalog_runtime_mutation_contexts
        WHERE id = p_context_id
          AND backend_pid = pg_backend_pid()
          AND transaction_id = txid_current();

        SELECT * INTO pending_record
        FROM public.catalog_runtime_pending_audits
        WHERE context_id = p_context_id;
        IF NOT FOUND THEN
          DELETE FROM public.catalog_runtime_mutation_contexts WHERE id = p_context_id;
          RETURN;
        END IF;

        IF NOT public.audit_evidence_catalog_receipt_matches(
          p_event_id,
          context_record.organization_id,
          context_record.actor_id,
          context_record.session_id,
          context_record.correlation_id,
          pending_record.target_type,
          pending_record.target_id,
          pending_record.operation,
          context_record.capability,
          context_record.assurance_reference,
          context_record.role_assignment_reference
        ) THEN
          RAISE EXCEPTION 'Matching Catalog audit evidence is required'
            USING ERRCODE = '42501';
        END IF;

        UPDATE public.catalog_runtime_pending_audits
        SET audited = true, event_id = p_event_id
        WHERE id = pending_record.id;
      END;
      $function$;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Catalog runtime completion must not be restored to direct Audit Infrastructure access"
  end
end
