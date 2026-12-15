require "rails_helper"
require_relative "../support/disposable_migration_database"

RSpec.describe "Brand authentication and permissions migration preflight" do
  BRAND_AUTH_PRE_MIGRATION_VERSION = "20261214200000"
  BRAND_AUTH_MIGRATION_VERSION = "20261214210000"

  it "rejects a legacy Owner retained by multiple Brands before changing the schema" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: BRAND_AUTH_PRE_MIGRATION_VERSION)
      first_scope = database.insert_reference_fixture
      second_scope = database.insert_reference_fixture
      owner_id = SecureRandom.uuid
      actor_id = SecureRandom.uuid

      database.execute(<<~SQL, [ owner_id ])
        INSERT INTO owner_identities (
          id, email, display_name, webauthn_user_handle, status, activated_at,
          security_version, lock_version, created_at, updated_at
        ) VALUES (
          $1, 'ambiguous-owner@example.test', 'Ambiguous Owner', 'ambiguous-owner-handle',
          'active', CURRENT_TIMESTAMP, 1, 0, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
        )
      SQL
      database.execute(<<~SQL, [ owner_id, actor_id, first_scope.fetch(:brand_id), second_scope.fetch(:brand_id) ])
        INSERT INTO brand_owner_memberships (
          id, brand_id, owner_identity_id, status, generation, effective_from,
          governance_policy_version, transition_actor_type, transition_actor_id,
          suspended_at, lock_version, created_at, updated_at
        ) VALUES
          (gen_random_uuid(), $3, $1, 'active', 1, CURRENT_TIMESTAMP,
           'qualified-majority-v2', 'system', $2, NULL, 0, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
          (gen_random_uuid(), $4, $1, 'suspended', 1, CURRENT_TIMESTAMP,
           'qualified-majority-v2', 'system', $2, CURRENT_TIMESTAMP, 0,
           CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
      SQL

      result = database.migrate_up!(version: BRAND_AUTH_MIGRATION_VERSION, allow_failure: true)

      expect(result).not_to be_success
      expect(result.stderr).to include(
        "Owner migration blocked: an Owner has retained memberships in multiple Brands"
      )
      expect(database.migration_versions).not_to include(BRAND_AUTH_MIGRATION_VERSION)
      expect(database.query_value(
        "SELECT to_regclass('public.owner_brand_assignments')"
      )).to be_nil
      expect(database.query_value(<<~SQL)).to eq("NO")
        SELECT is_nullable
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'brands'
          AND column_name = 'organization_id'
      SQL
    end
  end
end
