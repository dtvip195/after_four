class AddPlatformRootManagedDevices < ActiveRecord::Migration[8.1]
  def up
    create_table :platform_root_managed_devices, id: :uuid do |table|
      table.string :identity_digest, limit: 64, null: false
      table.string :label, limit: 120, null: false
      table.string :platform, limit: 32, null: false
      table.string :status, limit: 16, null: false, default: "pending"
      table.datetime :registered_at, null: false
      table.datetime :approved_at
      table.datetime :revoked_at
      table.string :revocation_reason, limit: 500
      table.timestamps
    end
    add_index :platform_root_managed_devices, :identity_digest,
      unique: true, name: "uq_platform_root_managed_device_identity"
    add_check_constraint :platform_root_managed_devices,
      "identity_digest ~ '^[0-9a-f]{64}$'",
      name: "platform_root_managed_devices_identity_digest"
    add_check_constraint :platform_root_managed_devices,
      "platform IN ('windows_server', 'macos', 'other_managed')",
      name: "platform_root_managed_devices_platform"
    add_check_constraint :platform_root_managed_devices,
      "status IN ('pending', 'active', 'revoked')",
      name: "platform_root_managed_devices_status"
    lifecycle_constraint = <<~SQL
      (status = 'pending' AND approved_at IS NULL AND revoked_at IS NULL) OR
      (status = 'active' AND approved_at IS NOT NULL AND revoked_at IS NULL) OR
      (status = 'revoked' AND revoked_at IS NOT NULL)
    SQL
    add_check_constraint :platform_root_managed_devices, lifecycle_constraint.squish,
      name: "platform_root_managed_devices_lifecycle"

    add_reference :platform_root_authentication_sessions,
      :platform_root_managed_device,
      type: :uuid,
      null: true,
      foreign_key: { on_delete: :restrict },
      index: { name: "ix_platform_root_sessions_managed_device" }

    create_table :platform_root_device_proofs, id: :uuid do |table|
      table.references :platform_root_managed_device,
        type: :uuid, null: false, foreign_key: { on_delete: :restrict },
        index: { name: "ix_platform_root_device_proofs_device" }
      table.string :nonce_digest, limit: 64, null: false
      table.string :request_fingerprint, limit: 64, null: false
      table.datetime :issued_at, null: false
      table.datetime :expires_at, null: false
      table.datetime :consumed_at, null: false
      table.timestamps
    end
    add_index :platform_root_device_proofs, :nonce_digest,
      unique: true, name: "uq_platform_root_device_proof_nonce"
    add_index :platform_root_device_proofs, :expires_at,
      name: "ix_platform_root_device_proofs_expiry"
    add_check_constraint :platform_root_device_proofs,
      "nonce_digest ~ '^[0-9a-f]{64}$' AND request_fingerprint ~ '^[0-9a-f]{64}$'",
      name: "platform_root_device_proofs_digest_format"
    add_check_constraint :platform_root_device_proofs,
      "issued_at <= consumed_at AND consumed_at <= expires_at",
      name: "platform_root_device_proofs_time_order"

    execute <<~SQL
      UPDATE public.platform_root_authentication_sessions
         SET revoked_at = CURRENT_TIMESTAMP,
             revocation_reason = 'managed_device_policy_activated',
             updated_at = CURRENT_TIMESTAMP
       WHERE revoked_at IS NULL;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Managed-device proof and session-binding evidence must be retained"
  end
end
