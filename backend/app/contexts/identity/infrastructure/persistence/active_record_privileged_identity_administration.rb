module Identity
  module Infrastructure
    module Persistence
      class ActiveRecordPrivilegedIdentityAdministration
        include Application::Ports::PrivilegedIdentityAdministration

        Snapshot = Application::Contracts::AdministrationSnapshot

        def initialize(membership_administration:)
          @membership_administration = membership_administration
        end

        def platform_counts(brand_ids:)
          {
            active_owners: OwnerBrandAssignmentRecord.where(
              brand_id: brand_ids,
              status: "active"
            ).count,
            workforce_accounts: UserRecord.where(brand_id: brand_ids).count
          }.freeze
        end

        def owner_identity(id:, lock: false)
          scope = lock ? OwnerIdentityRecord.lock : OwnerIdentityRecord
          scope.find_by(id:)&.then { |record| owner_snapshot(record) }
        end

        def update_owner_identity(id:, attributes:)
          record = OwnerIdentityRecord.lock.find(id)
          record.update!(attributes)
          owner_snapshot(record)
        end

        def revoke_owner_access(id:, reason:, now:)
          owner = OwnerIdentityRecord.lock.find(id)
          owner.update!(security_version: owner.security_version + 1)
          OwnerAuthenticationSessionRecord.where(
            owner_identity_id: owner.id,
            revoked_at: nil
          ).update_all(
            revoked_at: now,
            revocation_reason: reason.to_s.first(160),
            updated_at: now
          )
          owner_snapshot(owner)
        end

        def owner_has_active_assignment?(owner_identity_id:)
          OwnerBrandAssignmentRecord.exists?(owner_identity_id:, status: "active")
        end

        def active_owner_assignment(id:, brand_id:)
          OwnerBrandAssignmentRecord.lock.find_by(id:, brand_id:, status: "active")&.then do |record|
            Snapshot::OwnerBrandAssignment.new(
              id: record.id,
              owner_identity_id: record.owner_identity_id,
              brand_id: record.brand_id
            )
          end
        end

        def workforce_users(brand_ids:, status: nil, limit: 500)
          scope = UserRecord.where(brand_id: brand_ids).order(:brand_id, :username)
          scope = scope.where(status:) if status
          records = scope.limit(limit).to_a
          memberships = membership_administration.for_users(user_ids: records.map(&:id))
          records.map { |record| workforce_user_snapshot(record, memberships:) }
        end

        def revoke_root_session(root_identity_id:, session_id:, reason:, now:)
          record = PlatformRootAuthenticationSessionRecord.lock.find_by(
            id: session_id,
            platform_root_identity_id: root_identity_id
          )
          return unless record

          record.update!(revoked_at: now, revocation_reason: reason) unless record.revoked_at
          session_snapshot(record)
        end

        def active_root_session_count(now:)
          PlatformRootAuthenticationSessionRecord.where(revoked_at: nil)
            .where("idle_expires_at > ? AND absolute_expires_at > ?", now, now).count
        end

        def active_owner_recipients(brand_id:)
          owner_ids = OwnerBrandAssignmentRecord.where(brand_id:, status: "active")
            .pluck(:owner_identity_id)
          OwnerIdentityRecord.where(id: owner_ids, status: "active").map do |record|
            owner_snapshot(record)
          end
        end

        private

        def owner_snapshot(record)
          Snapshot::Owner.new(
            id: record.id,
            email: record.email,
            display_name: record.display_name,
            status: record.status,
            activated_at: record.activated_at,
            suspended_at: record.suspended_at,
            revoked_at: record.revoked_at
          )
        end

        def credential_snapshot(record)
          Snapshot::Credential.new(
            id: record.id,
            nickname: record.nickname,
            authenticator_attachment: record.authenticator_attachment,
            transports: record.respond_to?(:transports) ? record.transports : [],
            backup_eligible: record.backup_eligible,
            backed_up: record.backed_up,
            last_used_at: record.last_used_at,
            revoked_at: record.revoked_at,
            created_at: record.created_at
          )
        end

        def session_snapshot(record)
          Snapshot::Session.new(
            id: record.id,
            client_label: record.client_label,
            authenticated_at: record.authenticated_at,
            last_seen_at: record.last_seen_at,
            idle_expires_at: record.idle_expires_at,
            absolute_expires_at: record.absolute_expires_at,
            revoked_at: record.revoked_at,
            revocation_reason: record.revocation_reason
          )
        end

        attr_reader :membership_administration

        def workforce_user_snapshot(record, memberships:)
          Snapshot::WorkforceUser.new(
            id: record.id,
            brand_id: record.brand_id,
            username: record.username,
            email: record.email,
            status: record.status,
            memberships: memberships.fetch(record.id, []).freeze,
            updated_at: record.updated_at
          )
        end
      end
    end
  end
end
