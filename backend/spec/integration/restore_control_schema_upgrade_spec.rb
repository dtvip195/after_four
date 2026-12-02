require "rails_helper"
require_relative "../support/disposable_migration_database"

RSpec.describe "Restore Control schema upgrade" do
  let(:schema) { Platform::RestoreControl::Infrastructure::PostgresqlSchema }

  it "upgrades an existing owner-controlled schema without replacing retained ledger data" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        expect(schema.apply!(connection:, expected_owner: owner)).to eq(:installed)
        connection.exec(<<~SQL)
          INSERT INTO restore_control.generations (
            target_identity, target_generation, fencing_token, state, producer_identity,
            target_attestation, created_at
          ) VALUES (
            'upgrade-proof', '00000000-0000-0000-0000-000000000001', 1, 'quarantined',
            'schema-upgrade-spec',
            '{"version":"after-four.restore-target.v1","target_identity":"upgrade-proof","target_generation":"00000000-0000-0000-0000-000000000001","environment_identity":"spec","database_system_identity":"spec","storage_identity":"spec","postgresql_version":"18.7","observer_identity":"spec"}',
            now()
          );
          INSERT INTO restore_control.targets
            (target_identity, current_generation, current_fencing_token, state, updated_at)
          VALUES (
            'upgrade-proof', '00000000-0000-0000-0000-000000000001', 1, 'quarantined', now()
          );
          DROP FUNCTION restore_control.create_generation(varchar, uuid, varchar, jsonb, timestamptz);
          DROP FUNCTION restore_control.start_attempt(
            uuid, uuid, varchar, uuid, bigint, varchar, varchar, varchar, jsonb, jsonb, uuid, timestamptz
          );
          DROP FUNCTION restore_control.transition_attempt(uuid, varchar, timestamptz, varchar);
          DROP FUNCTION restore_control.record_evidence(
            uuid, varchar, varchar, uuid, uuid, varchar, timestamptz, varchar, varchar,
            varchar, varchar, varchar, jsonb
          );
          DROP FUNCTION restore_control.complete_attempt(uuid, timestamptz);
          DROP FUNCTION restore_control.promote_attempt(uuid, uuid, bigint, timestamptz);
          DROP FUNCTION restore_control.assert_complete_evidence(uuid);
          DROP FUNCTION restore_control.schema_version();
        SQL

        expect(schema.apply!(connection:, expected_owner: owner)).to eq(:upgraded)
        expect(connection.exec("SELECT restore_control.schema_version()").getvalue(0, 0)).to eq("2")
        restored_operations = [
          "restore_control.create_generation(varchar,uuid,varchar,jsonb,timestamptz)",
          "restore_control.start_attempt(uuid,uuid,varchar,uuid,bigint,varchar,varchar,varchar,jsonb,jsonb,uuid,timestamptz)",
          "restore_control.transition_attempt(uuid,varchar,timestamptz,varchar)",
          "restore_control.record_evidence(uuid,varchar,varchar,uuid,uuid,varchar,timestamptz,varchar,varchar,varchar,varchar,varchar,jsonb)",
          "restore_control.complete_attempt(uuid,timestamptz)",
          "restore_control.promote_attempt(uuid,uuid,bigint,timestamptz)",
          "restore_control.assert_complete_evidence(uuid)"
        ]
        restored_operations.each do |identity|
          expect(connection.exec_params("SELECT to_regprocedure($1) IS NOT NULL", [ identity ]).getvalue(0, 0))
            .to eq("t"), identity
        end
        expect(connection.exec("SELECT count(*) FROM restore_control.targets").getvalue(0, 0)).to eq("1")
        expect(schema.apply!(connection:, expected_owner: owner)).to eq(:current)
      end
    end
  end

  it "refuses to upgrade a schema outside the expected owner boundary" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)

        expect do
          schema.apply!(connection:, expected_owner: "unexpected_restore_owner")
        end.to raise_error(schema::SchemaOwnershipError, /schema owner/)
      end
    end
  end

  it "refuses to bless an existing schema with a missing lifecycle trigger" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec("DROP TRIGGER restore_control_attempt_transition ON restore_control.attempts")

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /trigger manifest differs/)
      end
    end
  end

  it "refuses to bless an existing schema with a disabled append-only trigger" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec(
          "ALTER TABLE restore_control.evidence DISABLE TRIGGER restore_control_evidence_append_only"
        )

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /trigger manifest differs/)
      end
    end
  end

  it "refuses to bless an existing schema with a missing integrity constraint" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec(<<~SQL)
          ALTER TABLE restore_control.generations
            DROP CONSTRAINT restore_control_generations_accepted_attempt_fk
        SQL

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /constraint manifest differs/)
      end
    end
  end

  it "refuses to bless an existing schema with an altered enforcement function" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec(<<~SQL)
          CREATE OR REPLACE FUNCTION restore_control.enforce_attempt_transition()
          RETURNS trigger LANGUAGE plpgsql
          SET search_path TO pg_catalog, pg_temp AS $function$
          BEGIN
            RETURN NEW;
          END;
          $function$;
        SQL

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /function manifest differs/)
      end
    end
  end

  it "refuses to bless an existing schema with an unexpected relation" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec("CREATE TABLE restore_control.unexpected_relation (value integer)")

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /relation manifest differs/)
      end
    end
  end

  it "refuses current-version operation-function drift instead of silently repairing it" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec(<<~SQL)
          ALTER FUNCTION restore_control.create_generation(varchar, uuid, varchar, jsonb, timestamptz)
            SECURITY INVOKER
        SQL

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /function manifest differs/)
      end
    end
  end

  it "refuses an unexpected schema-owned type" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec("CREATE TYPE restore_control.unexpected_state AS ENUM ('unexpected')")

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /type manifest differs/)
      end
    end
  end

  it "does not execute an unverified schema-version function" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec(<<~SQL)
          CREATE OR REPLACE FUNCTION restore_control.schema_version()
          RETURNS integer LANGUAGE plpgsql VOLATILE
          SET search_path TO pg_catalog, pg_temp AS $function$
          BEGIN
            CREATE TABLE restore_control.version_function_side_effect (value integer);
            RETURN 2;
          END;
          $function$;
        SQL

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /function manifest differs/)
        expect(
          connection.exec("SELECT to_regclass('restore_control.version_function_side_effect') IS NULL")
            .getvalue(0, 0)
        ).to eq("t")
      end
    end
  end

  it "refuses relation persistence drift" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec("ALTER TABLE restore_control.evidence SET UNLOGGED")

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /relation structure manifest differs/)
      end
    end
  end

  it "refuses column-definition drift" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec(<<~SQL)
          ALTER TABLE restore_control.evidence
            ALTER COLUMN evidence_type TYPE varchar(121)
        SQL

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /column manifest differs/)
      end
    end
  end

  it "refuses column-level privilege drift" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec("GRANT UPDATE(state) ON restore_control.attempts TO PUBLIC")

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /column manifest differs/)
      end
    end
  end

  it "refuses rewrite-rule drift" do
    DisposableMigrationDatabase.open do |database|
      database.with_sql_connection do |connection|
        owner = connection.exec("SELECT current_user").getvalue(0, 0)
        schema.apply!(connection:, expected_owner: owner)
        connection.exec(<<~SQL)
          CREATE RULE restore_control_attempts_rule_drift AS
            ON UPDATE TO restore_control.attempts DO ALSO NOTHING
        SQL

        expect do
          schema.apply!(connection:, expected_owner: owner)
        end.to raise_error(schema::SchemaVersionError, /relation structure manifest differs/)
      end
    end
  end
end
