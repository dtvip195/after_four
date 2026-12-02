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
end
