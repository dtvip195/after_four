require "rails_helper"
require_relative "../support/disposable_migration_database"

RSpec.describe "Organization audit PostgreSQL privilege boundary" do
  it "permits only the exact append function and denies runtime privilege escalation" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      ids = install_fixture(database)
      roles = provision_roles(database)

      inserted = database.execute_as(roles.fetch(:runtime), append_sql(ids)).first
      replayed = database.execute_as(roles.fetch(:runtime), append_sql(ids)).first
      expect(inserted.fetch("disposition")).to eq("inserted_in_current_transaction")
      expect(replayed.fetch("disposition")).to eq("matched_existing_in_current_snapshot")

      denied = [
        "INSERT INTO organization_audit_events (id) VALUES (gen_random_uuid())",
        "UPDATE organization_audit_events SET outcome = 'changed'",
        "DELETE FROM organization_audit_events",
        "TRUNCATE organization_audit_events",
        "INSERT INTO organization_audit_event_catalog (registration_id) VALUES (gen_random_uuid())",
        "ALTER TABLE organization_audit_events ADD COLUMN forbidden text",
        "DROP TABLE organization_audit_events",
        "CREATE OR REPLACE FUNCTION public.audit_evidence_append_organization_event() RETURNS void LANGUAGE sql AS 'SELECT'",
        "SET ROLE #{roles.fetch(:schema_owner)}",
        "GRANT #{roles.fetch(:schema_owner)} TO #{roles.fetch(:runtime)}"
      ]
      denied.each { |sql| expect_sqlstate(database, roles.fetch(:runtime), sql, "42501") }

      expect_sqlstate(database, roles.fetch(:outsider), append_sql(ids), "42501")

      database.execute_as(roles.fetch(:schema_owner), "CREATE TABLE public.audit_future_object (id uuid)")
      expect_sqlstate(
        database,
        roles.fetch(:runtime),
        "INSERT INTO public.audit_future_object VALUES (gen_random_uuid())",
        "42501"
      )
      database.execute_as(
        roles.fetch(:schema_owner),
        "CREATE FUNCTION public.audit_future_function() RETURNS integer LANGUAGE sql AS 'SELECT 1'"
      )
      expect_sqlstate(database, roles.fetch(:runtime), "SELECT public.audit_future_function()", "42501")
    end
  end

  def install_fixture(database)
    organization_id = database.insert_reference_fixture.fetch(:organization_id)
    registration_id = SecureRandom.uuid
    actor_id = SecureRandom.uuid
    database.execute(<<~SQL)
      INSERT INTO organization_audit_event_catalog (
        registration_id, producer_key, event_type, event_version, actor_type,
        session_reference_mode, target_reference_mode, correlation_mode, causation_mode,
        idempotency_mode, system_invocation_mode, allowed_outcomes, metadata_max_bytes,
        failure_class, owner_decision_reference, owner_decision_date
      ) VALUES (
        '#{registration_id}', 'test.producer', 'test.event', 1, 'human', 'optional',
        'forbidden', 'optional', 'optional', 'required', 'forbidden', ARRAY['recorded'],
        1024, 'atomic_fail_closed', 'test-only', DATE '2026-11-27'
      )
    SQL
    { organization_id:, registration_id:, actor_id:, event_id: SecureRandom.uuid }
  end

  def provision_roles(database)
    suffix = database.name.delete_prefix("after_four_migration_evidence_test_").downcase
    roles = {
      schema_owner: "af_schema_owner_#{suffix}",
      function_owner: "af_function_owner_#{suffix}",
      runtime: "af_runtime_#{suffix}",
      outsider: "af_outsider_#{suffix}"
    }
    database.track_owned_roles!(*roles.values)
    database.execute(roles.values.map { |role| "CREATE ROLE #{role} NOINHERIT" }.join("; "))
    database.execute(<<~SQL)
      REVOKE CREATE ON SCHEMA public FROM PUBLIC;
      GRANT USAGE, CREATE ON SCHEMA public TO #{roles.fetch(:schema_owner)};
      GRANT USAGE ON SCHEMA public TO #{roles.fetch(:runtime)}, #{roles.fetch(:function_owner)};
      ALTER TABLE organization_audit_event_catalog OWNER TO #{roles.fetch(:schema_owner)};
      ALTER TABLE organization_audit_events OWNER TO #{roles.fetch(:schema_owner)};
      ALTER FUNCTION audit_evidence_outcomes_well_formed(text[]) OWNER TO #{roles.fetch(:schema_owner)};
      ALTER FUNCTION audit_evidence_metadata_keys_well_formed(text[]) OWNER TO #{roles.fetch(:schema_owner)};
      ALTER FUNCTION audit_evidence_reject_row_mutation() OWNER TO #{roles.fetch(:schema_owner)};
      ALTER FUNCTION audit_evidence_append_organization_event(
        uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint, timestamptz,
        uuid, uuid, uuid, uuid, varchar, uuid, varchar, jsonb
      ) OWNER TO #{roles.fetch(:function_owner)};
      GRANT SELECT ON organization_audit_event_catalog TO #{roles.fetch(:function_owner)};
      GRANT SELECT, INSERT ON organization_audit_events TO #{roles.fetch(:function_owner)};
      GRANT EXECUTE ON FUNCTION audit_evidence_outcomes_well_formed(text[]) TO #{roles.fetch(:function_owner)};
      GRANT EXECUTE ON FUNCTION audit_evidence_metadata_keys_well_formed(text[]) TO #{roles.fetch(:function_owner)};
      GRANT EXECUTE ON FUNCTION audit_evidence_append_organization_event(
        uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint, timestamptz,
        uuid, uuid, uuid, uuid, varchar, uuid, varchar, jsonb
      ) TO #{roles.fetch(:runtime)};
      ALTER DEFAULT PRIVILEGES FOR ROLE #{roles.fetch(:schema_owner)} REVOKE ALL ON TABLES FROM PUBLIC;
      ALTER DEFAULT PRIVILEGES FOR ROLE #{roles.fetch(:schema_owner)} REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
    SQL
    roles
  end

  def append_sql(ids)
    <<~SQL
      SELECT * FROM audit_evidence_append_organization_event(
        '#{ids.fetch(:event_id)}'::uuid, '#{ids.fetch(:organization_id)}'::uuid,
        '#{ids.fetch(:registration_id)}'::uuid, 'atomic_fail_closed'::varchar,
        'test.producer'::varchar, 'attempt-1'::varchar, 'test.event'::varchar, 1::smallint,
        '2026-11-27T00:00:00Z'::timestamptz, '#{ids.fetch(:actor_id)}'::uuid,
        NULL::uuid, NULL::uuid, NULL::uuid, NULL::varchar, NULL::uuid,
        'recorded'::varchar, '{}'::jsonb
      )
    SQL
  end

  def expect_sqlstate(database, role, sql, expected)
    database.execute_as(role, sql)
    raise "expected PostgreSQL denial"
  rescue PG::Error => error
    expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq(expected)
  end
end
