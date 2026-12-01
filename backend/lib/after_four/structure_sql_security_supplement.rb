module AfterFour
  module StructureSqlSecuritySupplement
    DUMP_COMPLETE = <<~SQL.chomp.freeze
      --
      -- PostgreSQL database dump complete
      --
    SQL

    REQUIRED_DUMP_FRAGMENTS = [
      "CREATE FUNCTION public.prevent_audit_event_mutation() RETURNS trigger",
      "CREATE TABLE public.organization_audit_event_catalog ("
    ].freeze
    ACTIVATION_MIGRATION_VERSION = "('20261201110000')".freeze

    SUPPLEMENT_MARKER = "-- AFTER FOUR security supplement: immutable audit registration and ACL".freeze
    SUPPLEMENT = <<~SQL.chomp.freeze
      --
      #{SUPPLEMENT_MARKER}
      --

      REVOKE ALL ON FUNCTION public.prevent_audit_event_mutation() FROM PUBLIC;

      INSERT INTO public.organization_audit_event_catalog (
          registration_id, producer_key, event_type, event_version, actor_type,
          system_producer_key, system_producer_version, session_reference_mode,
          target_reference_mode, target_type, correlation_mode, causation_mode,
          idempotency_mode, system_invocation_mode, allowed_outcomes,
          allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
          failure_class, owner_decision_reference, owner_decision_date
      ) VALUES (
          'a4000000-0000-4000-8000-000000000001'::uuid,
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

    module_function

    def apply!(path)
      structure = File.read(path)
      return unless structure.include?(ACTIVATION_MIGRATION_VERSION)

      REQUIRED_DUMP_FRAGMENTS.each do |fragment|
        raise "structure dump is missing required object: #{fragment}" unless structure.include?(fragment)
      end
      raise "structure dump already contains the security supplement" if structure.include?(SUPPLEMENT_MARKER)
      unless structure.scan(DUMP_COMPLETE).length == 1
        raise "structure dump must contain exactly one completion marker"
      end

      File.write(path, structure.sub(DUMP_COMPLETE, "#{SUPPLEMENT}\n\n#{DUMP_COMPLETE}"))
    end
  end
end
