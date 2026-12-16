require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Inactive Permission Grant reconciliation migration" do
  self.use_transactional_tests = false

  RECONCILIATION_PREVIOUS_VERSION = 20261216179000
  RECONCILIATION_FORWARD_VERSION = "20261216180000"
  RECONCILIATION_INACTIVE_IDENTIFIERS = %w[
    workforce.staff.read reports.view reports.export
  ].freeze

  it "archives inactive identifiers, keeps valid grants, and blocks reactivation" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: RECONCILIATION_PREVIOUS_VERSION)
      fixture = seed_profile(database)

      database.migrate_up!(version: RECONCILIATION_FORWARD_VERSION)

      expect(database.execute(<<~SQL).column_values(0)).to eq([ "pos.orders.read" ])
        SELECT capability_code FROM permission_grants
        WHERE permission_profile_revision_id = '#{fixture.fetch(:revision_id)}'
        ORDER BY capability_code
      SQL
      evidence = database.execute(<<~SQL)
        SELECT id, capability_code, reconciliation_reason
        FROM deprecated_permission_grant_evidence
        WHERE permission_profile_revision_id = '#{fixture.fetch(:revision_id)}'
        ORDER BY capability_code
      SQL
      expect(evidence.map { |row| row.fetch("capability_code") })
        .to eq(RECONCILIATION_INACTIVE_IDENTIFIERS.sort)
      expect(evidence.map { |row| row.fetch("id") })
        .to contain_exactly(*fixture.fetch(:inactive_grant_ids))
      expect(evidence.map { |row| row.fetch("reconciliation_reason") }.uniq)
        .to eq([ "not_registered_by_runtime_authorization" ])

      expect do
        database.execute(<<~SQL)
          INSERT INTO permission_grants (
            id, permission_profile_revision_id, capability_code, created_at, updated_at
          ) VALUES (
            gen_random_uuid(), '#{fixture.fetch(:revision_id)}', 'reports.view',
            statement_timestamp(), statement_timestamp()
          )
        SQL
      end.to raise_error(PG::CheckViolation)

      expect do
        database.execute(<<~SQL)
          DELETE FROM deprecated_permission_grant_evidence
          WHERE id = '#{fixture.fetch(:inactive_grant_ids).first}'
        SQL
      end.to raise_error(PG::InsufficientPrivilege, /immutable/i)
    end
  end

  it "declares the evidence-preserving rollback boundary" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!

      rollback = database.migrate!(target: RECONCILIATION_PREVIOUS_VERSION, allow_failure: true)

      expect(rollback).not_to be_success
      expect(rollback.stderr).to include("ActiveRecord::IrreversibleMigration")
      expect(database.migration_versions).to include(RECONCILIATION_FORWARD_VERSION)
    end
  end

  private

  def seed_profile(database)
    brand_id = SecureRandom.uuid
    owner_id = SecureRandom.uuid
    profile_id = SecureRandom.uuid
    revision_id = SecureRandom.uuid
    grant_ids = RECONCILIATION_INACTIVE_IDENTIFIERS.to_h do |identifier|
      [ identifier, SecureRandom.uuid ]
    end

    database.execute(<<~SQL)
      INSERT INTO brands (id, name, slug, created_at, updated_at)
      VALUES ('#{brand_id}', 'Permission Reconciliation', 'permission-reconciliation',
              statement_timestamp(), statement_timestamp());
      INSERT INTO owner_identities (
        id, owner_code, email, display_name, status, activated_at, created_at, updated_at
      ) VALUES (
        '#{owner_id}', 'permission-owner', 'permission-owner@example.test',
        'Permission Owner', 'active', statement_timestamp(), statement_timestamp(),
        statement_timestamp()
      );
      INSERT INTO permission_profiles (
        id, brand_id, name, description, status, created_at, updated_at
      ) VALUES (
        '#{profile_id}', '#{brand_id}', 'Reconciliation profile',
        'Contains active and inactive permission evidence', 'active',
        statement_timestamp(), statement_timestamp()
      );
      INSERT INTO permission_profile_revisions (
        id, permission_profile_id, brand_id, version, status,
        created_by_owner_identity_id, published_at, created_at, updated_at
      ) VALUES (
        '#{revision_id}', '#{profile_id}', '#{brand_id}', 1, 'published',
        '#{owner_id}', statement_timestamp(), statement_timestamp(), statement_timestamp()
      );
      INSERT INTO permission_grants (
        id, permission_profile_revision_id, capability_code, created_at, updated_at
      ) VALUES
        ('#{grant_ids.fetch("workforce.staff.read")}', '#{revision_id}',
         'workforce.staff.read', statement_timestamp(), statement_timestamp()),
        ('#{grant_ids.fetch("reports.view")}', '#{revision_id}',
         'reports.view', statement_timestamp(), statement_timestamp()),
        ('#{grant_ids.fetch("reports.export")}', '#{revision_id}',
         'reports.export', statement_timestamp(), statement_timestamp()),
        (gen_random_uuid(), '#{revision_id}', 'pos.orders.read',
         statement_timestamp(), statement_timestamp());
    SQL

    { revision_id:, inactive_grant_ids: grant_ids.values.freeze }.freeze
  end
end
