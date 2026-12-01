require "rails_helper"
require "json"
require_relative "../support/disposable_migration_database"

RSpec.describe "PostgreSQL security provisioning" do
  it "bootstraps a fresh database so migrations create objects as a non-login owner" do
    DisposableMigrationDatabase.open do |database|
      manifest = security_manifest(database)
      database.track_owned_roles!(*manifest.roles.values)

      database.with_sql_connection do |connection|
        provisioner(connection, manifest).bootstrap!
        expect(verifier(connection, manifest).bootstrap_call).to be_success
      end

      expect_sqlstate_as(
        database, manifest.fetch(:runtime),
        "CREATE TABLE public.runtime_forbidden (id uuid)", "42501"
      )
      database.execute_as(manifest.fetch(:migration_executor), <<~SQL)
        SET ROLE #{quoted(manifest.fetch(:application_owner))};
        CREATE TABLE public.bootstrap_owned (id uuid PRIMARY KEY);
      SQL
      expect(database.query_value(<<~SQL)).to eq(manifest.fetch(:application_owner))
        SELECT owners.rolname
        FROM pg_class AS tables
        JOIN pg_roles AS owners ON owners.oid = tables.relowner
        WHERE tables.oid = 'public.bootstrap_owned'::regclass
      SQL

      database.execute_as(manifest.fetch(:migration_executor), <<~SQL)
        SET ROLE #{quoted(manifest.fetch(:restore_owner))};
        CREATE SCHEMA bootstrap_restore_owned;
      SQL
      expect(database.query_value(<<~SQL)).to eq(manifest.fetch(:restore_owner))
        SELECT owners.rolname
        FROM pg_namespace AS schemas
        JOIN pg_roles AS owners ON owners.oid = schemas.nspowner
        WHERE schemas.nspname = 'bootstrap_restore_owned'
      SQL
    end
  end

  it "provisions exact role, ownership, ACL, reader and restore-controller guarantees" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      Platform::RestoreControl::Infrastructure::PostgresqlLedger.new(
        connection_factory: -> { raise "not used" }
      )
      database.execute(Platform::RestoreControl::Infrastructure::PostgresqlSchema::SQL)
      ids = install_audit_fixture(database)
      manifest = security_manifest(database)
      database.track_owned_roles!(*manifest.roles.values)

      database.with_sql_connection do |connection|
        provisioner(connection, manifest).apply!
        expect(verifier(connection, manifest).call).to be_success
      end
      password = SecureRandom.hex(32)
      database.execute(<<~SQL)
        ALTER ROLE #{quoted(manifest.fetch(:runtime))} PASSWORD '#{password}'
      SQL
      with_runtime_login(database, manifest.fetch(:runtime), password) do |runtime|
        expect(runtime.exec("SELECT session_user, current_user").first.values).to eq(
          [ manifest.fetch(:runtime), manifest.fetch(:runtime) ]
        )
        appended = runtime.exec(append_sql(ids)).first
        expect(appended.fetch("disposition")).to eq("inserted_in_current_transaction")
        expect_sqlstate(runtime, "UPDATE public.organization_audit_events SET outcome = 'changed'", "42501")
        expect(runtime.exec("SELECT count(*) FROM public.role_assignments").getvalue(0, 0)).to eq("0")
        expect_sqlstate(runtime, "INSERT INTO public.role_assignments DEFAULT VALUES", "42501")
        expect_sqlstate(runtime, "INSERT INTO public.session_mfa_assurances DEFAULT VALUES", "42501")
        expect_sqlstate(runtime, "SET ROLE #{quoted(manifest.fetch(:application_owner))}", "42501")
        expect_sqlstate(runtime, "SET session_replication_role = replica", "42501")
      end

      reader_count = database.execute_as(
        manifest.fetch(:audit_reader), "SELECT count(*) FROM public.organization_audit_events"
      ).getvalue(0, 0)
      expect(reader_count).to eq("1")
      expect_sqlstate_as(
        database, manifest.fetch(:audit_reader),
        "DELETE FROM public.organization_audit_events", "42501"
      )

      install_restore_generation(database, manifest.fetch(:restore_controller))
      restore_count = database.execute_as(
        manifest.fetch(:restore_reader), "SELECT count(*) FROM restore_control.generations"
      ).getvalue(0, 0)
      expect(restore_count).to eq("1")
      expect_sqlstate_as(
        database, manifest.fetch(:restore_reader),
        "INSERT INTO restore_control.targets VALUES ('forbidden', gen_random_uuid(), 1, 'quarantined', now())",
        "42501"
      )
      expect_sqlstate_as(
        database, manifest.fetch(:restore_controller),
        "TRUNCATE restore_control.evidence", "42501"
      )

      migration_identity = database.execute_as(
        manifest.fetch(:migration_executor),
        "SET ROLE #{quoted(manifest.fetch(:application_owner))}; SELECT current_user"
      ).getvalue(0, 0)
      expect(migration_identity).to eq(manifest.fetch(:application_owner))

      outsider = "afb_outsider_#{SecureRandom.hex(4)}"
      database.track_owned_roles!(outsider)
      database.execute("CREATE ROLE #{quoted(outsider)} NOLOGIN NOINHERIT")
      expect_sqlstate_as(database, outsider, append_sql(ids.merge(event_id: SecureRandom.uuid)), "42501")

      database.execute(<<~SQL)
        GRANT UPDATE ON public.organization_audit_events TO #{quoted(manifest.fetch(:runtime))};
        GRANT USAGE ON SCHEMA public TO #{quoted(outsider)};
        GRANT SELECT ON public.organization_audit_events TO #{quoted(outsider)};
        GRANT #{quoted(manifest.fetch(:application_owner))} TO #{quoted(manifest.fetch(:runtime))}
          WITH INHERIT TRUE, SET TRUE, ADMIN FALSE;
        GRANT #{quoted(manifest.fetch(:audit_owner))} TO #{quoted(outsider)}
          WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;
        ALTER DEFAULT PRIVILEGES FOR ROLE #{quoted(manifest.fetch(:audit_owner))}
          GRANT SELECT ON TABLES TO #{quoted(outsider)};
        ALTER ROLE #{quoted(manifest.fetch(:runtime))} IN DATABASE #{quoted(database.name)}
          SET statement_timeout = '1ms';
      SQL
      database.with_sql_connection do |connection|
        drift = verifier(connection, manifest).call
        expect(drift).not_to be_success
        expect(drift.violations.join("\n")).to include("organization_audit_events privileges differ")
        expect(drift.violations.join("\n")).to include("unexpected grantee #{outsider}")
        expect(drift.violations.join("\n")).to include("default ACL exposes")
        expect(drift.violations.join("\n")).to include("memberships differ")
        expect(drift.violations.join("\n")).to include("#{outsider} has unexpected membership")
        expect(drift.violations.join("\n")).to include("has database role settings")

        provisioner(connection, manifest).apply!
        expect(verifier(connection, manifest).call).to be_success
      end
      expect_sqlstate_as(database, outsider, "SET ROLE #{quoted(manifest.fetch(:audit_owner))}", "42501")
      expect_sqlstate_as(database, outsider, "SELECT * FROM public.organization_audit_events", "42501")

      database.execute_as(manifest.fetch(:audit_owner), <<~SQL)
        BEGIN;
        ALTER TABLE public.organization_audit_events DISABLE TRIGGER organization_audit_events_reject_update_delete;
        UPDATE public.organization_audit_events SET outcome = 'owner_bypass';
        ROLLBACK;
      SQL
      expect(database.query_value("SELECT outcome FROM public.organization_audit_events")).to eq("recorded")

      database.execute("CREATE VIEW public.unreviewed_security_view AS SELECT 1 AS value")
      database.with_sql_connection do |connection|
        expect(verifier(connection, manifest).call.violations).to include(
          "relation public.unreviewed_security_view is unclassified"
        )
        expect { provisioner(connection, manifest).apply! }.to raise_error(
          Platform::DatabaseSecurity::Infrastructure::Provisioner::PrerequisiteMissing,
          /does not classify relation kinds: unreviewed_security_view/
        )
      end
      database.execute("DROP VIEW public.unreviewed_security_view")
    end
  end

  it "rolls back roles and ownership when provisioning fails after ownership transfer" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      database.execute(Platform::RestoreControl::Infrastructure::PostgresqlSchema::SQL)
      manifest = security_manifest(database)
      database.track_owned_roles!(*manifest.roles.values)
      original_owner = database.query_value(<<~SQL)
        SELECT owners.rolname
        FROM pg_class AS tables
        JOIN pg_roles AS owners ON owners.oid = tables.relowner
        WHERE tables.oid = 'public.organizations'::regclass
      SQL

      database.with_sql_connection do |connection|
        expect do
          provisioner(connection, manifest).apply!(
            failure_injector: ->(stage) { raise "injected provisioning failure" if stage == :after_ownership }
          )
        end.to raise_error("injected provisioning failure")
      end

      expect(database.query_value("SELECT count(*) FROM pg_roles WHERE rolname = '#{manifest.fetch(:runtime)}'")).to eq("0")
      expect(database.query_value(<<~SQL)).to eq(original_owner)
        SELECT owners.rolname
        FROM pg_class AS tables
        JOIN pg_roles AS owners ON owners.oid = tables.relowner
        WHERE tables.oid = 'public.organizations'::regclass
      SQL
      database.with_sql_connection do |connection|
        result = verifier(connection, manifest).call
        expect(result).not_to be_success
        expect(result.violations).to include("missing role #{manifest.fetch(:runtime)}")
      end
    end
  end

  def security_manifest(database)
    suffix = database.name.split("_").last.first(8)
    Platform::DatabaseSecurity::Infrastructure::RoleManifest.new(prefix: "afb_#{suffix}")
  end

  def provisioner(connection, manifest)
    Platform::DatabaseSecurity::Infrastructure::Provisioner.new(connection:, manifest:)
  end

  def verifier(connection, manifest)
    Platform::DatabaseSecurity::Infrastructure::Verifier.new(connection:, manifest:)
  end

  def install_audit_fixture(database)
    organization_id = database.insert_reference_fixture.fetch(:organization_id)
    registration_id = SecureRandom.uuid
    database.execute(<<~SQL)
      INSERT INTO public.organization_audit_event_catalog (
        registration_id, producer_key, event_type, event_version, actor_type,
        session_reference_mode, target_reference_mode, correlation_mode, causation_mode,
        idempotency_mode, system_invocation_mode, allowed_outcomes, metadata_max_bytes,
        failure_class, owner_decision_reference, owner_decision_date
      ) VALUES (
        '#{registration_id}', 'security.provisioning', 'security.provisioned', 1, 'human',
        'optional', 'forbidden', 'optional', 'optional', 'required', 'forbidden', ARRAY['recorded'],
        1024, 'atomic_fail_closed', 'delegated-security-program', DATE '2026-12-01'
      )
    SQL
    {
      organization_id:, registration_id:, actor_id: SecureRandom.uuid,
      event_id: SecureRandom.uuid
    }
  end

  def append_sql(ids)
    <<~SQL
      SELECT * FROM public.audit_evidence_append_organization_event(
        '#{ids.fetch(:event_id)}'::uuid, '#{ids.fetch(:organization_id)}'::uuid,
        '#{ids.fetch(:registration_id)}'::uuid, 'atomic_fail_closed'::varchar,
        'security.provisioning'::varchar, 'provisioning-attempt'::varchar,
        'security.provisioned'::varchar, 1::smallint, '2026-12-01T00:00:00Z'::timestamptz,
        '#{ids.fetch(:actor_id)}'::uuid, NULL::uuid, NULL::uuid, NULL::uuid,
        NULL::varchar, NULL::uuid, 'recorded'::varchar, '{}'::jsonb
      )
    SQL
  end

  def install_restore_generation(database, role)
    generation = SecureRandom.uuid
    attestation = Platform::RestoreControl::Domain::TargetGenerationAttestation.new(
      target_identity: "security-test",
      target_generation: generation,
      environment_identity: "local.security-proof",
      database_system_identity: "postgres.security-proof",
      storage_identity: "database.security-test",
      postgresql_version: "18.7",
      observer_identity: "database.security.spec"
    )
    encoded_attestation = PG::Connection.escape_string(JSON.generate(attestation.to_h))
    database.execute_as(role, <<~SQL)
      INSERT INTO restore_control.generations (
        target_identity, target_generation, fencing_token, state, producer_identity,
        target_attestation, created_at
      ) VALUES (
        'security-test', '#{generation}'::uuid, 1, 'quarantined', 'acceptance',
        '#{encoded_attestation}'::jsonb, now()
      )
    SQL
  end

  def with_runtime_login(database, username, password)
    configuration = database.rails_configuration(username:, password:)
    connection = PG.connect(
      host: configuration.fetch(:host), port: configuration.fetch(:port),
      dbname: configuration.fetch(:database), user: username, password:
    )
    yield connection
  ensure
    connection&.close
  end

  def expect_sqlstate(connection, sql, expected)
    connection.exec(sql)
    raise "expected PostgreSQL denial"
  rescue PG::Error => error
    expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq(expected)
  end

  def expect_sqlstate_as(database, role, sql, expected)
    database.execute_as(role, sql)
    raise "expected PostgreSQL denial"
  rescue PG::Error => error
    expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq(expected)
  end

  def quoted(value)
    PG::Connection.quote_ident(value)
  end
end
