require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Default-role backfill migration" do
  self.use_transactional_tests = false

  it "backfills every Brand without changing memberships and rolls back while unassigned" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: 20261216180000)
      root_id = SecureRandom.uuid
      brand_ids = [ SecureRandom.uuid, SecureRandom.uuid ]
      database.execute(<<~SQL)
        INSERT INTO platform_root_identities (
          id, singleton_key, email, display_name, webauthn_user_handle,
          status, activated_at, created_at, updated_at
        ) VALUES (
          '#{root_id}', 1, 'root-backfill@example.test', 'Root Backfill',
          'root-backfill-handle', 'active', statement_timestamp(),
          statement_timestamp(), statement_timestamp()
        );

        INSERT INTO brands (
          id, name, slug, platform_status, created_at, updated_at
        ) VALUES
          ('#{brand_ids.first}', 'Backfill One', 'backfill-one', 'active',
           statement_timestamp(), statement_timestamp()),
          ('#{brand_ids.last}', 'Backfill Two', 'backfill-two', 'active',
           statement_timestamp(), statement_timestamp());
      SQL

      database.migrate_up!(version: 20261217120000)

      expect(database.query_value(<<~SQL)).to eq("4")
        SELECT count(*) FROM permission_profiles
        WHERE system_key IN ('staff', 'manager')
      SQL
      expect(database.query_value(<<~SQL)).to eq("2")
        SELECT count(*)
        FROM permission_profile_revisions AS managers
        JOIN permission_profiles AS manager_profiles
          ON manager_profiles.id = managers.permission_profile_id
         AND manager_profiles.system_key = 'manager'
        JOIN permission_profile_revisions AS staff
          ON staff.id = managers.parent_permission_profile_revision_id
         AND staff.brand_id = managers.brand_id
        JOIN permission_profiles AS staff_profiles
          ON staff_profiles.id = staff.permission_profile_id
         AND staff_profiles.system_key = 'staff'
      SQL
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*) FROM workforce_branch_memberships
      SQL

      database.migrate!(target: 20261216180000)
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*)
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'permission_profiles'
          AND column_name = 'system_key'
      SQL
    end
  end
end
