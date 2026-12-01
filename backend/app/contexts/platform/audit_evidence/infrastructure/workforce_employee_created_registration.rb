module Platform
  module AuditEvidence
    module Infrastructure
      module WorkforceEmployeeCreatedRegistration
        REGISTRATION_ID = "a4000000-0000-4000-8000-000000000001"
        PRODUCER_KEY = "workforce.employee_administration"
        EVENT_TYPE = "workforce.employee.created"
        EVENT_VERSION = 1
        FAILURE_CLASS = "security_critical"

        REGISTRATION_ATTRIBUTES = {
          registration_id: REGISTRATION_ID,
          failure_class: FAILURE_CLASS,
          producer_key: PRODUCER_KEY,
          event_type: EVENT_TYPE,
          event_version: EVENT_VERSION
        }.freeze

        CATALOG_INSERT_SQL = <<~SQL.chomp.freeze
          INSERT INTO public.organization_audit_event_catalog (
              registration_id, producer_key, event_type, event_version, actor_type,
              system_producer_key, system_producer_version, session_reference_mode,
              target_reference_mode, target_type, correlation_mode, causation_mode,
              idempotency_mode, system_invocation_mode, allowed_outcomes,
              allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
              failure_class, owner_decision_reference, owner_decision_date
          ) VALUES (
              '#{REGISTRATION_ID}'::uuid,
              '#{PRODUCER_KEY}',
              '#{EVENT_TYPE}',
              #{EVENT_VERSION},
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
              '#{FAILURE_CLASS}',
              'SECURITY_PROGRAM_2026-12-01_WORKSTREAM_A_EMPLOYEE_CREATED',
              DATE '2026-12-01'
          );
        SQL
      end
    end
  end
end
