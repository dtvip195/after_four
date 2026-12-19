require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Platform Root managed-device governance migration", :b2_database do
  self.use_transactional_tests = false

  PRE_GOVERNANCE_VERSION = 20261218110100
  GOVERNANCE_VERSION = "20261219120000"

  it "revokes populated ungoverned devices and legacy sessions before enforcing active governance" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_GOVERNANCE_VERSION)
      root_id = SecureRandom.uuid
      device_id = SecureRandom.uuid
      session_id = SecureRandom.uuid
      now = "2026-12-19 10:00:00+00"

      database.execute(<<~SQL, [ root_id, now ])
        INSERT INTO platform_root_identities (
          id, singleton_key, email, display_name, webauthn_user_handle, status,
          activated_at, security_version, created_at, updated_at
        ) VALUES ($1, 1, 'governance-migration@example.test', 'Governance migration',
          'governance-migration-handle', 'active', $2, 1, $2, $2)
      SQL
      database.execute(<<~SQL, [ device_id, Digest::SHA256.hexdigest("legacy-governance-device"), now ])
        INSERT INTO platform_root_managed_devices (
          id, identity_digest, label, platform, status, registered_at, approved_at,
          created_at, updated_at
        ) VALUES ($1, $2, 'Legacy device', 'macos', 'active', $3, $3, $3, $3)
      SQL
      database.execute(<<~SQL, [ session_id, root_id, device_id, now ])
        INSERT INTO platform_root_authentication_sessions (
          id, platform_root_identity_id, platform_root_managed_device_id,
          secret_verifier_digest, csrf_verifier_digest, authenticated_at, last_seen_at,
          idle_expires_at, absolute_expires_at, security_version, created_at, updated_at,
          authentication_method, totp_step
        ) VALUES ($1, $2, $3, repeat('a', 64), repeat('b', 64), $4::timestamptz,
          $4::timestamptz, $4::timestamptz + interval '15 minutes',
          $4::timestamptz + interval '8 hours', 1, $4::timestamptz, $4::timestamptz,
          'pin_totp', 1)
      SQL

      database.migrate_up!(version: GOVERNANCE_VERSION)

      expect(database.query_value(<<~SQL)).to eq("revoked")
        SELECT status FROM platform_root_managed_devices WHERE id = '#{device_id}'
      SQL
      expect(database.query_value(<<~SQL)).to eq("managed_device_governance_required")
        SELECT revocation_reason
        FROM platform_root_authentication_sessions
        WHERE id = '#{session_id}'
      SQL
      expect(database.query_value(<<~SQL)).to eq("t")
        SELECT EXISTS (
          SELECT 1 FROM pg_constraint
          WHERE conname = 'platform_root_managed_devices_active_governance'
        )
      SQL
    end
  end

  it "is forward-only after the governance boundary" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      rollback = database.migrate!(target: PRE_GOVERNANCE_VERSION, allow_failure: true)

      expect(rollback).not_to be_success
      expect(rollback.stderr).to include("ActiveRecord::IrreversibleMigration")
      expect(database.migration_versions).to include(GOVERNANCE_VERSION)
    end
  end
end
