module Identity
  module Infrastructure
    module Adapters
      class ActiveRecordManagedDeviceGovernanceStore
        include Platform::Administration::Application::Ports::ManagedDeviceGovernanceStore

        def register(identity_digest:, label:, platform:, actor_id:, session_id: nil, now:)
          @current_session_id = session_id
          ensure_active_root!(actor_id)
          Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.create!(
            identity_digest:, label:, platform:, status: "pending", registered_at: now,
            registered_by_platform_root_identity_id: actor_id,
            registered_by_platform_root_session_id: @current_session_id,
            created_at: now, updated_at: now
          )
        end

        def approve(id:, actor_id:, reason:, session_id: nil, now:)
          @current_session_id = session_id
          ensure_active_root!(actor_id)
          record = Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.lock.find(id)
          raise Platform::Administration::Application::Errors::InvalidInput unless record.status == "pending"
          if record.registered_by_platform_root_identity_id.to_s == actor_id.to_s &&
              (record.registered_by_platform_root_session_id.blank? || @current_session_id.blank? ||
                record.registered_by_platform_root_session_id.to_s == @current_session_id.to_s)
            raise Platform::Administration::Application::Errors::InvalidInput
          end

          record.update!(
            status: "active", approved_at: now,
            approved_by_platform_root_identity_id: actor_id,
            approved_by_platform_root_session_id: @current_session_id,
            approval_reason: reason
          )
          record
        end

        def revoke(id:, actor_id:, reason:, session_id: nil, now:)
          @current_session_id = session_id
          ensure_active_root!(actor_id)
          record = Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.lock.find(id)
          raise Platform::Administration::Application::Errors::InvalidInput if record.status == "revoked"

          record.update!(
            status: "revoked", revoked_at: now,
            revoked_by_platform_root_identity_id: actor_id, revocation_reason: reason
          )
          record.authentication_sessions.where(revoked_at: nil).update_all(
            revoked_at: now, revocation_reason: "managed_device_revoked", updated_at: now
          )
          record
        end

        private

        def ensure_active_root!(id)
          root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.find(id)
          return if root.status == "active"

          raise Platform::Administration::Application::Errors::InvalidInput
        end
      end
    end
  end
end
