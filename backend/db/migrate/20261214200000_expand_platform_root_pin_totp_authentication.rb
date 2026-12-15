class ExpandPlatformRootPinTotpAuthentication < ActiveRecord::Migration[8.1]
  def up
    change_table :platform_root_identities, bulk: true do |t|
      t.string :account_identifier, limit: 100
      t.string :pin_digest, limit: 255
      t.integer :pin_failed_attempts, null: false, default: 0
      t.datetime :pin_locked_until
      t.text :totp_secret
      t.text :pending_totp_secret
      t.datetime :totp_confirmed_at
      t.bigint :totp_last_consumed_step
      t.datetime :recovery_materials_acknowledged_at
      t.string :authentication_policy_version, limit: 64
    end

    add_index :platform_root_identities, "lower(account_identifier)",
      unique: true,
      where: "account_identifier IS NOT NULL",
      name: "uq_platform_root_account_identifier"
    add_check_constraint :platform_root_identities,
      "pin_failed_attempts >= 0",
      name: "platform_root_pin_failed_attempts_nonnegative"
    add_check_constraint :platform_root_identities,
      "account_identifier IS NULL OR account_identifier ~ '^[A-Za-z0-9][A-Za-z0-9._-]{2,99}$'",
      name: "platform_root_account_identifier_format"
    add_check_constraint :platform_root_identities,
      "totp_last_consumed_step IS NULL OR totp_last_consumed_step >= 0",
      name: "platform_root_totp_step_nonnegative"

    change_column_null :platform_root_authentication_sessions, :authenticated_credential_id, true
    change_table :platform_root_authentication_sessions, bulk: true do |t|
      t.string :authentication_method, null: false, default: "legacy_webauthn", limit: 32
      t.bigint :totp_step
    end
    add_check_constraint :platform_root_authentication_sessions,
      "authentication_method IN ('legacy_webauthn', 'pin_totp')",
      name: "platform_root_session_authentication_method"
    add_check_constraint :platform_root_authentication_sessions,
      "(authentication_method = 'legacy_webauthn' AND authenticated_credential_id IS NOT NULL AND totp_step IS NULL) OR " \
        "(authentication_method = 'pin_totp' AND authenticated_credential_id IS NULL AND totp_step IS NOT NULL)",
      name: "platform_root_session_authentication_evidence"

    change_column_null :platform_root_step_up_assurances, :credential_id, true
    change_table :platform_root_step_up_assurances, bulk: true do |t|
      t.string :authentication_method, null: false, default: "legacy_webauthn", limit: 32
      t.bigint :totp_step
    end
    add_check_constraint :platform_root_step_up_assurances,
      "authentication_method IN ('legacy_webauthn', 'totp')",
      name: "platform_root_assurance_authentication_method"
    add_check_constraint :platform_root_step_up_assurances,
      "(authentication_method = 'legacy_webauthn' AND credential_id IS NOT NULL AND totp_step IS NULL) OR " \
        "(authentication_method = 'totp' AND credential_id IS NULL AND totp_step IS NOT NULL)",
      name: "platform_root_assurance_authentication_evidence"

    create_table :platform_root_recovery_credentials, id: :uuid do |t|
      t.uuid :platform_root_identity_id, null: false
      t.string :purpose, null: false, limit: 32
      t.string :verifier_digest, null: false, limit: 64
      t.integer :verifier_version, null: false, default: 1
      t.string :status, null: false, default: "active", limit: 24
      t.datetime :last_used_at
      t.datetime :revoked_at
      t.string :revocation_reason, limit: 160
      t.timestamps
    end
    add_foreign_key :platform_root_recovery_credentials, :platform_root_identities,
      on_delete: :restrict
    add_index :platform_root_recovery_credentials,
      [ :platform_root_identity_id, :purpose ],
      unique: true,
      where: "status = 'active'",
      name: "uq_platform_root_active_recovery_purpose"
    add_check_constraint :platform_root_recovery_credentials,
      "purpose IN ('pin_reset', 'totp_recovery')",
      name: "platform_root_recovery_credential_purpose"
    add_check_constraint :platform_root_recovery_credentials,
      "verifier_digest ~ '^[0-9a-f]{64}$'",
      name: "platform_root_recovery_credential_digest"
    add_check_constraint :platform_root_recovery_credentials,
      "verifier_version > 0",
      name: "platform_root_recovery_credential_version_positive"
    add_check_constraint :platform_root_recovery_credentials,
      "status IN ('active', 'revoked')",
      name: "platform_root_recovery_credential_status"
    add_check_constraint :platform_root_recovery_credentials,
      "(status = 'active' AND revoked_at IS NULL) OR (status = 'revoked' AND revoked_at IS NOT NULL)",
      name: "platform_root_recovery_credential_lifecycle"

    create_table :platform_root_recovery_ceremonies, id: :uuid do |t|
      t.uuid :platform_root_identity_id, null: false
      t.uuid :recovery_credential_id, null: false
      t.string :purpose, null: false, limit: 32
      t.string :token_digest, null: false, limit: 64
      t.text :pending_totp_secret
      t.string :status, null: false, default: "pending", limit: 24
      t.integer :failed_attempts, null: false, default: 0
      t.datetime :expires_at, null: false
      t.datetime :completed_at
      t.datetime :cancelled_at
      t.timestamps
    end
    add_foreign_key :platform_root_recovery_ceremonies, :platform_root_identities,
      on_delete: :restrict
    add_foreign_key :platform_root_recovery_ceremonies, :platform_root_recovery_credentials,
      column: :recovery_credential_id,
      on_delete: :restrict
    add_index :platform_root_recovery_ceremonies,
      [ :platform_root_identity_id, :purpose ],
      unique: true,
      where: "status = 'pending'",
      name: "uq_platform_root_pending_recovery_ceremony"
    add_index :platform_root_recovery_ceremonies, :expires_at
    add_check_constraint :platform_root_recovery_ceremonies,
      "purpose IN ('pin_reset', 'totp_recovery')",
      name: "platform_root_recovery_ceremony_purpose"
    add_check_constraint :platform_root_recovery_ceremonies,
      "token_digest ~ '^[0-9a-f]{64}$'",
      name: "platform_root_recovery_ceremony_digest"
    add_check_constraint :platform_root_recovery_ceremonies,
      "failed_attempts >= 0",
      name: "platform_root_recovery_ceremony_attempts_nonnegative"
    add_check_constraint :platform_root_recovery_ceremonies,
      "status IN ('pending', 'completed', 'cancelled', 'expired')",
      name: "platform_root_recovery_ceremony_status"
    add_check_constraint :platform_root_recovery_ceremonies,
      "(purpose = 'pin_reset' AND pending_totp_secret IS NULL) OR " \
        "(purpose = 'totp_recovery' AND ((status = 'pending') = (pending_totp_secret IS NOT NULL)))",
      name: "platform_root_recovery_ceremony_totp_secret"
    add_check_constraint :platform_root_recovery_ceremonies,
      "(status = 'completed') = (completed_at IS NOT NULL)",
      name: "platform_root_recovery_ceremony_completion"
  end

  def down
    drop_table :platform_root_recovery_ceremonies
    drop_table :platform_root_recovery_credentials

    if column_exists?(:platform_root_step_up_assurances, :authentication_method)
      remove_check_constraint :platform_root_step_up_assurances,
        name: "platform_root_assurance_authentication_evidence"
      remove_check_constraint :platform_root_step_up_assurances,
        name: "platform_root_assurance_authentication_method"
      remove_column :platform_root_step_up_assurances, :totp_step
      remove_column :platform_root_step_up_assurances, :authentication_method
      change_column_null :platform_root_step_up_assurances, :credential_id, false
    end

    remove_check_constraint :platform_root_authentication_sessions,
      name: "platform_root_session_authentication_evidence"
    remove_check_constraint :platform_root_authentication_sessions,
      name: "platform_root_session_authentication_method"
    remove_column :platform_root_authentication_sessions, :totp_step
    remove_column :platform_root_authentication_sessions, :authentication_method
    change_column_null :platform_root_authentication_sessions, :authenticated_credential_id, false

    remove_check_constraint :platform_root_identities,
      name: "platform_root_totp_step_nonnegative"
    remove_check_constraint :platform_root_identities,
      name: "platform_root_account_identifier_format"
    remove_check_constraint :platform_root_identities,
      name: "platform_root_pin_failed_attempts_nonnegative"
    remove_index :platform_root_identities, name: "uq_platform_root_account_identifier"
    remove_columns :platform_root_identities,
      :account_identifier,
      :pin_digest,
      :pin_failed_attempts,
      :pin_locked_until,
      :totp_secret,
      :pending_totp_secret,
      :totp_confirmed_at,
      :totp_last_consumed_step,
      :recovery_materials_acknowledged_at,
      :authentication_policy_version
  end
end
