require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Platform Root managed-device runtime database privileges", :b2_database do
  self.use_transactional_tests = false

  it "allows governed managed-device writes and proof append through the runtime role" do
    DisposableMigrationDatabase.open do |database|
      database.load_structure!
      database.migrate!
      manifest = provision_database_security!(database)
      runtime_role = manifest.fetch(:runtime)

      expect(table_privilege(database, runtime_role, "platform_root_managed_devices", "SELECT"))
        .to eq("t")
      expect(table_privilege(database, runtime_role, "platform_root_managed_devices", "INSERT"))
        .to eq("t")
      expect(table_privilege(database, runtime_role, "platform_root_managed_devices", "UPDATE"))
        .to eq("t")
      expect(table_privilege(database, runtime_role, "platform_root_managed_devices", "DELETE"))
        .to eq("f")

      expect(table_privilege(database, runtime_role, "platform_root_device_proofs", "SELECT"))
        .to eq("t")
      expect(table_privilege(database, runtime_role, "platform_root_device_proofs", "INSERT"))
        .to eq("t")
      expect(table_privilege(database, runtime_role, "platform_root_device_proofs", "UPDATE"))
        .to eq("f")
      expect(table_privilege(database, runtime_role, "platform_root_device_proofs", "DELETE"))
        .to eq("f")

      expect(function_privilege(
        database,
        runtime_role,
        "public.identity_select_workforce_branch(uuid, character varying, uuid)",
        "EXECUTE"
      )).to eq("t")
      expect(function_privilege(
        database,
        runtime_role,
        "public.identity_compare_and_select_workforce_branch(" \
          "uuid, character varying, uuid, integer)",
        "EXECUTE"
      )).to eq("t")
      expect(database.query_value(<<~SQL)).to eq("t")
        SELECT EXISTS (
          SELECT 1 FROM pg_constraint
          WHERE conname = 'platform_root_sessions_require_managed_device'
            AND conrelid = 'public.platform_root_authentication_sessions'::regclass
        )
      SQL
    end
  end

  private

  def provision_database_security!(database)
    prefix = "after_four_device_#{Process.pid}_#{SecureRandom.hex(3)}"
    manifest = Platform::DatabaseSecurity::Infrastructure::RoleManifest.new(prefix:)
    database.track_owned_roles!(*manifest.roles.values)
    database.with_sql_connection do |connection|
      provisioner = Platform::DatabaseSecurity::Infrastructure::Provisioner.new(
        connection:,
        manifest:
      )
      provisioner.bootstrap!
      connection.exec(
        "SET ROLE #{PG::Connection.quote_ident(manifest.fetch(:restore_owner))}"
      )
      Platform::RestoreControl::Infrastructure::PostgresqlSchema.apply!(
        connection:,
        expected_owner: manifest.fetch(:restore_owner)
      )
      connection.exec("RESET ROLE")
      provisioner.apply!
    end
    manifest
  end

  def table_privilege(database, role, table, privilege)
    database.execute(
      "SELECT has_table_privilege($1, $2, $3)",
      [ role, "public.#{table}", privilege ]
    ).getvalue(0, 0)
  end

  def function_privilege(database, role, function, privilege)
    database.execute(
      "SELECT has_function_privilege($1, $2, $3)",
      [ role, function, privilege ]
    ).getvalue(0, 0)
  end
end
