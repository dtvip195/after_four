require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Platform Root managed-device binding migration", :b2_database do
  self.use_transactional_tests = false

  PRE_BINDING_VERSION = 20261217137400
  BINDING_VERSION = "20261218100000"

  it "revokes populated legacy sessions before enforcing the binding constraint" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_BINDING_VERSION)
      root_id = SecureRandom.uuid
      session_id = SecureRandom.uuid
      now = "2026-12-18 10:00:00+00"

      database.execute(<<~SQL, [ root_id, now ])
        INSERT INTO platform_root_identities (
          id, singleton_key, email, display_name, webauthn_user_handle, status,
          activated_at, security_version, created_at, updated_at
        ) VALUES (
          $1, 1, 'legacy-root@example.test', 'Legacy Root', 'legacy-root-handle',
          'active', $2, 1, $2, $2
        );
      SQL
      database.execute(<<~SQL, [ session_id, root_id, now ])
        INSERT INTO platform_root_authentication_sessions (
          id, platform_root_identity_id, secret_verifier_digest,
          csrf_verifier_digest, authenticated_credential_id, authenticated_at,
          last_seen_at, idle_expires_at, absolute_expires_at, security_version,
          created_at, updated_at, authentication_method, totp_step
        ) VALUES (
          $1, $2, repeat('a', 64), repeat('b', 64), NULL, $3::timestamptz, $3::timestamptz,
          $3::timestamptz + interval '15 minutes', $3::timestamptz + interval '8 hours', 1,
          $3::timestamptz, $3::timestamptz,
          'pin_totp', 1
        );
      SQL

      database.migrate_up!(version: BINDING_VERSION)
      expect(
        database.execute(<<~SQL, [ session_id ]).getvalue(0, 0)
          SELECT revocation_reason
          FROM platform_root_authentication_sessions
          WHERE id = $1
        SQL
      ).to eq("managed_device_binding_required")
      expect(database.query_value(<<~SQL)).to eq("t")
        SELECT revoked_at IS NOT NULL
        FROM platform_root_authentication_sessions
        WHERE id = '#{session_id}'
      SQL

      expect(database.query_value(<<~SQL)).to eq("t")
        SELECT EXISTS (
          SELECT 1 FROM pg_constraint
          WHERE conname = 'platform_root_sessions_require_managed_device'
            AND conrelid = 'public.platform_root_authentication_sessions'::regclass
        )
      SQL
    end
  end

  it "is forward-only after the binding boundary" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!

      rollback = database.migrate!(target: PRE_BINDING_VERSION, allow_failure: true)

      expect(rollback).not_to be_success
      expect(rollback.stderr).to include("ActiveRecord::IrreversibleMigration")
      expect(database.migration_versions).to include(BINDING_VERSION)
    end
  end
end
