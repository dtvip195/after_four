class CompleteOrganizationAuditEvidence < ActiveRecord::Migration[8.1]
  REGISTRATION_ID = "a4000000-0000-4000-8000-000000000001"

  def up
    execute <<~SQL
      ALTER FUNCTION public.prevent_audit_event_mutation()
        SET search_path = pg_catalog, public;
      REVOKE ALL ON FUNCTION public.prevent_audit_event_mutation() FROM PUBLIC;

      CREATE TRIGGER audit_events_reject_truncate
      BEFORE TRUNCATE ON public.audit_events
      FOR EACH STATEMENT EXECUTE FUNCTION public.prevent_audit_event_mutation();

      INSERT INTO public.organization_audit_event_catalog (
        registration_id, producer_key, event_type, event_version, actor_type,
        system_producer_key, system_producer_version, session_reference_mode,
        target_reference_mode, target_type, correlation_mode, causation_mode,
        idempotency_mode, system_invocation_mode, allowed_outcomes,
        allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
        failure_class, owner_decision_reference, owner_decision_date
      ) VALUES (
        '#{REGISTRATION_ID}'::uuid,
        'workforce.employee_administration',
        'workforce.employee.created',
        1,
        'human',
        NULL,
        NULL,
        'required',
        'required',
        'workforce.employee',
        'required',
        'forbidden',
        'required',
        'forbidden',
        ARRAY['succeeded']::varchar[],
        ARRAY['assurance_reference', 'role_assignment_reference']::varchar[],
        ARRAY['assurance_reference', 'role_assignment_reference']::varchar[],
        1024,
        'security_critical',
        'SECURITY_PROGRAM_2026-12-01_WORKSTREAM_A_EMPLOYEE_CREATED',
        DATE '2026-12-01'
      );
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "approved append-only Organization audit catalog registrations cannot be removed"
  end
end
