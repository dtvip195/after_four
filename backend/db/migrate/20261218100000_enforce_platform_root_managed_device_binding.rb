class EnforcePlatformRootManagedDeviceBinding < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      UPDATE public.platform_root_authentication_sessions
         SET revoked_at = CURRENT_TIMESTAMP,
             revocation_reason = COALESCE(revocation_reason, 'managed_device_binding_required'),
             updated_at = CURRENT_TIMESTAMP
       WHERE platform_root_managed_device_id IS NULL
         AND revoked_at IS NULL;
    SQL

    add_check_constraint :platform_root_authentication_sessions,
      "platform_root_managed_device_id IS NOT NULL OR revoked_at IS NOT NULL",
      name: "platform_root_sessions_require_managed_device"
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Platform Root managed-device binding is a forward-only security boundary"
  end
end
