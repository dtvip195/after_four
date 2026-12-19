class GovernPlatformRootManagedDevices < ActiveRecord::Migration[8.1]
  def up
    add_reference :platform_root_managed_devices,
      :registered_by_platform_root_identity,
      type: :uuid,
      null: true,
      index: { name: "ix_platform_root_devices_registered_by" }
    add_reference :platform_root_managed_devices,
      :approved_by_platform_root_identity,
      type: :uuid,
      null: true,
      index: { name: "ix_platform_root_devices_approved_by" }
    add_reference :platform_root_managed_devices,
      :revoked_by_platform_root_identity,
      type: :uuid,
      null: true,
      index: { name: "ix_platform_root_devices_revoked_by" }
    add_column :platform_root_managed_devices, :registered_by_platform_root_session_id, :uuid
    add_column :platform_root_managed_devices, :approved_by_platform_root_session_id, :uuid
    add_column :platform_root_managed_devices, :approval_reason, :string, limit: 500

    execute <<~SQL
      UPDATE public.platform_root_authentication_sessions AS sessions
         SET revoked_at = CURRENT_TIMESTAMP,
             revocation_reason = COALESCE(sessions.revocation_reason, 'managed_device_governance_required'),
             updated_at = CURRENT_TIMESTAMP
       WHERE sessions.revoked_at IS NULL
         AND sessions.platform_root_managed_device_id IN (
           SELECT devices.id
             FROM public.platform_root_managed_devices AS devices
            WHERE devices.status = 'active'
              AND (
                devices.registered_by_platform_root_identity_id IS NULL
                OR devices.approved_by_platform_root_identity_id IS NULL
                OR NULLIF(BTRIM(devices.approval_reason), '') IS NULL
              )
         );

      UPDATE public.platform_root_managed_devices
         SET status = 'revoked',
             revoked_at = COALESCE(revoked_at, CURRENT_TIMESTAMP),
             revocation_reason = COALESCE(revocation_reason, 'managed_device_governance_required'),
             updated_at = CURRENT_TIMESTAMP
       WHERE status = 'active'
         AND (
           registered_by_platform_root_identity_id IS NULL
           OR approved_by_platform_root_identity_id IS NULL
           OR NULLIF(BTRIM(approval_reason), '') IS NULL
         );

      ALTER TABLE public.platform_root_managed_devices
        ADD CONSTRAINT platform_root_managed_devices_active_governance
        CHECK (
          status <> 'active'
          OR (
            registered_by_platform_root_identity_id IS NOT NULL
            AND approved_by_platform_root_identity_id IS NOT NULL
            AND NULLIF(BTRIM(approval_reason), '') IS NOT NULL
          )
        );

      ALTER TABLE public.platform_root_managed_devices
        ADD CONSTRAINT platform_root_managed_devices_approval_separation
        CHECK (
          approved_by_platform_root_identity_id IS NULL
          OR registered_by_platform_root_identity_id IS NULL
          OR approved_by_platform_root_identity_id <> registered_by_platform_root_identity_id
          OR (
            registered_by_platform_root_session_id IS NOT NULL
            AND approved_by_platform_root_session_id IS NOT NULL
            AND approved_by_platform_root_session_id <> registered_by_platform_root_session_id
          )
        );
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Managed-device governance and audit provenance are forward-only security controls"
  end
end
