require "rails_helper"
require_relative "../support/disposable_migration_database"

RSpec.describe "Stage E scope integrity migration" do
  PRE_SCOPE_INTEGRITY_VERSION = "20261213040400"
  SCOPE_INTEGRITY_VERSION = "20261214001000"

  SCOPE_CONSTRAINTS = %w[
    fk_branch_profiles_branch_scope
    fk_customer_access_actor_scope
    fk_customer_access_branch_scope
    fk_customer_access_profile_scope
    fk_customer_consent_actor_scope
    fk_customer_consent_branch_scope
    fk_customer_consent_profile_scope
    fk_customer_notes_actor_scope
    fk_customer_notes_branch_scope
    fk_customer_notes_profile_scope
    fk_customer_phone_profile_scope
    fk_customer_privacy_actor_scope
    fk_customer_privacy_profile_scope
    fk_customer_profiles_branch_scope
    fk_customer_profiles_created_actor_scope
    fk_customer_profiles_org_brand
    fk_customer_profiles_updated_actor_scope
    fk_loyalty_accounts_org_brand
    fk_loyalty_accounts_profile_scope
    fk_loyalty_adjustments_account_scope
    fk_loyalty_adjustments_branch_scope
    fk_loyalty_adjustments_decide_actor_scope
    fk_loyalty_adjustments_ledger_scope
    fk_loyalty_adjustments_request_actor_scope
    fk_loyalty_ledger_account_scope
    fk_loyalty_ledger_actor_scope
    fk_loyalty_ledger_branch_scope
    fk_loyalty_ledger_reversal_scope
    fk_loyalty_redemptions_account_scope
    fk_loyalty_redemptions_actor_scope
    fk_loyalty_redemptions_branch_scope
    fk_loyalty_redemptions_ledger_scope
    fk_loyalty_redemptions_order_scope
  ].freeze

  SUPPORTING_INDEXES = %w[
    uq_branches_id_organization
    uq_customer_profiles_id_organization
    uq_customer_profiles_id_org_brand
    uq_loyalty_accounts_id_organization
    uq_loyalty_ledger_id_account_org
  ].freeze

  it "adds the complete composite scope contract and rejects cross-scope writes" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!

      expect(database.migration_versions).to include(SCOPE_INTEGRITY_VERSION)
      expect(database.query_values(<<~SQL)).to match_array(SCOPE_CONSTRAINTS)
        SELECT conname
          FROM pg_constraint
         WHERE connamespace = 'public'::regnamespace
           AND conname IN (#{quoted_list(SCOPE_CONSTRAINTS)})
      SQL
      expect(database.query_values(<<~SQL)).to match_array(SUPPORTING_INDEXES)
        SELECT indexname
          FROM pg_indexes
         WHERE schemaname = 'public'
           AND indexname IN (#{quoted_list(SUPPORTING_INDEXES)})
      SQL

      branch_scope = database.insert_reference_fixture
      unrelated_scope = database.insert_reference_fixture

      expect do
        insert_branch_profile(
          database,
          branch_id: branch_scope.fetch(:branch_id),
          organization_id: unrelated_scope.fetch(:organization_id),
          brand_id: unrelated_scope.fetch(:brand_id)
        )
      end.to raise_error(PG::ForeignKeyViolation, /fk_branch_profiles_branch_scope/)
    end
  end

  it "fails atomically when existing Stage E data has inconsistent scope" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_SCOPE_INTEGRITY_VERSION)
      branch_scope = database.insert_reference_fixture
      unrelated_scope = database.insert_reference_fixture
      profile_id = insert_branch_profile(
        database,
        branch_id: branch_scope.fetch(:branch_id),
        organization_id: unrelated_scope.fetch(:organization_id),
        brand_id: unrelated_scope.fetch(:brand_id)
      )

      result = database.migrate_up!(version: SCOPE_INTEGRITY_VERSION, allow_failure: true)

      expect(result).not_to be_success
      expect(result.stderr).to include("fk_branch_profiles_branch_scope")
      expect(database.migration_versions).not_to include(SCOPE_INTEGRITY_VERSION)
      expect(database.query_value(
        "SELECT count(*) FROM branch_operational_profiles WHERE id = '#{profile_id}'"
      )).to eq("1")
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*)
          FROM pg_constraint
         WHERE connamespace = 'public'::regnamespace
           AND conname IN (#{quoted_list(SCOPE_CONSTRAINTS)})
      SQL
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*)
          FROM pg_indexes
         WHERE schemaname = 'public'
           AND indexname IN (#{quoted_list(SUPPORTING_INDEXES)})
      SQL
    end
  end

  def insert_branch_profile(database, branch_id:, organization_id:, brand_id:)
    id = SecureRandom.uuid
    actor_id = SecureRandom.uuid
    database.execute(<<~SQL, [ id, branch_id, organization_id, brand_id, actor_id ])
      INSERT INTO branch_operational_profiles (
        id, branch_id, organization_id, brand_id, onboarding_status,
        prerequisites, operational_settings, created_by_actor_id, updated_by_actor_id,
        created_by_actor_type, updated_by_actor_type, lock_version, created_at, updated_at
      ) VALUES (
        $1, $2, $3, $4, 'configuring', '{}'::jsonb, '{}'::jsonb, $5, $5,
        'platform_root', 'platform_root', 0, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
      )
    SQL
    id
  end

  def quoted_list(values)
    values.map { |value| "'#{value}'" }.join(", ")
  end
end
