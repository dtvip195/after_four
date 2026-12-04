class AllowExactAssortmentSecondaryEvidence < ActiveRecord::Migration[8.1]
  def up
    restore_replay_lookup_without_catalog_table_privilege!
    permit_only_the_assortment_menu_secondary_row!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "complete Assortment evidence and least-privilege replay lookup cannot be removed safely"
  end

  private

  def restore_replay_lookup_without_catalog_table_privilege!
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

  def permit_only_the_assortment_menu_secondary_row!
    execute <<~SQL
      DO $migration$
      DECLARE
        definition text;
        old_guard constant text := $old$IF context_record.target_id IS NOT NULL
          AND context_record.target_id IS DISTINCT FROM (new_row->>'id')::uuid THEN$old$;
        new_guard constant text := $new$IF context_record.target_id IS NOT NULL
          AND context_record.target_id IS DISTINCT FROM (new_row->>'id')::uuid
          AND NOT (
            context_record.operation = 'assortment_upsert'
            AND TG_TABLE_NAME = 'catalog_branch_menus'
          ) THEN$new$;
      BEGIN
        definition := pg_get_functiondef(
          'public.catalog_guard_runtime_mutation()'::regprocedure
        );
        IF position(old_guard IN definition) = 0 THEN
          RAISE EXCEPTION 'Expected Catalog target guard definition was not found';
        END IF;
        definition := replace(definition, old_guard, new_guard);
        EXECUTE definition;
      END;
      $migration$;

      REVOKE ALL ON FUNCTION public.catalog_guard_runtime_mutation() FROM PUBLIC;
    SQL
  end
end
