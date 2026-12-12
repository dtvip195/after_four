module Identity
  module Infrastructure
    module Persistence
      class ActiveRecordPrivilegedIdentityAdministration
        include Application::Ports::PrivilegedIdentityAdministration

        Snapshot = Application::Contracts::AdministrationSnapshot

        def platform_counts(organization_ids:)
          {
            active_owners: BrandOwnerMembershipRecord.where(status: "active").count,
            pending_owner_invitations: OwnerInvitationRecord.where(status: "pending").count,
            workforce_accounts: UserRecord.where(organization_id: organization_ids).count
          }.freeze
        end

        def owner_memberships(brand_id: nil, owner_identity_id: nil, statuses: nil, limit: 300)
          scope = BrandOwnerMembershipRecord.includes(:owner_identity, :owner_invitation).order(created_at: :desc)
          scope = scope.where(brand_id:) if brand_id
          scope = scope.where(owner_identity_id:) if owner_identity_id
          scope = scope.where(status: statuses) if statuses
          scope.limit(limit).map { |record| membership_snapshot(record) }
        end

        def owner_identity(id:, lock: false)
          scope = lock ? OwnerIdentityRecord.lock : OwnerIdentityRecord
          record = scope.find_by(id:)
          record && owner_snapshot(record)
        end

        def owner_identity_by_email(email:)
          record = OwnerIdentityRecord.find_by(email:)
          record && owner_snapshot(record)
        end

        def create_owner_identity(email:, display_name:, status:)
          owner_snapshot(OwnerIdentityRecord.create!(
            email:,
            display_name:,
            webauthn_user_handle: WebAuthn.generate_user_id,
            status:
          ))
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

        def owner_has_active_membership?(owner_identity_id:)
          BrandOwnerMembershipRecord.where(
            owner_identity_id:,
            status: "active"
          ).exists?
        end

        def revoke_ready_recovery_grants(owner_identity_id:, now:)
          OwnerRecoveryGrantRecord.where(
            owner_identity_id:,
            status: "ready"
          ).update_all(status: "revoked", revoked_at: now, updated_at: now)
        end

        def create_owner_recovery_grant(owner_identity_id:, root_identity_id:, reason:,
          token_digest:, expires_at:)
          record = OwnerRecoveryGrantRecord.create!(
            owner_identity_id:,
            authorized_by_root_id: root_identity_id,
            reason:,
            token_digest:,
            status: "ready",
            expires_at:
          )
          Snapshot::RecoveryGrant.new(
            id: record.id,
            owner_identity_id: record.owner_identity_id,
            status: record.status,
            expires_at: record.expires_at,
            created_at: record.created_at
          )
        end

        def initial_membership_exists?(brand_id:)
          BrandOwnerMembershipRecord.where(
            brand_id:,
            status: %w[invited active suspended]
          ).exists?
        end

        def create_initial_invitation_and_membership(brand_id:, owner_identity_id:, email:,
          token_digest:, root_identity_id:, policy_version:, expires_at:)
          predecessor = BrandOwnerMembershipRecord.where(
            brand_id:,
            owner_identity_id:
          ).order(generation: :desc).first
          invitation = OwnerInvitationRecord.create!(
            brand_id:,
            owner_identity_id:,
            email:,
            token_digest:,
            status: "pending",
            invited_by_type: "platform_root",
            invited_by_id: root_identity_id,
            expires_at:
          )
          BrandOwnerMembershipRecord.create!(
            brand_id:,
            owner_identity_id:,
            owner_invitation_id: invitation.id,
            status: "invited",
            generation: predecessor ? predecessor.generation + 1 : 1,
            predecessor_membership_id: predecessor&.id,
            governance_policy_version: policy_version,
            transition_actor_type: "platform_root",
            transition_actor_id: root_identity_id
          )
          invitation_snapshot(invitation)
        end

        def reissue_owner_invitation_token(invitation_id:, expected_brand_id:,
          expected_owner_identity_id:, token_digest:, now:)
          invitation = OwnerInvitationRecord.lock.find_by(id: invitation_id)
          return unless invitation
          return unless invitation.brand_id == expected_brand_id
          return unless invitation.owner_identity_id == expected_owner_identity_id
          return unless invitation.status == "pending" && invitation.accepted_at.nil? &&
            invitation.revoked_at.nil? && invitation.expires_at > now

          membership = BrandOwnerMembershipRecord.lock.find_by(
            owner_invitation_id: invitation.id,
            brand_id: invitation.brand_id,
            owner_identity_id: invitation.owner_identity_id,
            status: "invited"
          )
          return unless membership

          previous_generation = invitation.token_generation
          invitation.update!(
            token_digest:,
            token_generation: previous_generation + 1,
            updated_at: now
          )
          {
            invitation: invitation_snapshot(invitation),
            membership_id: membership.id,
            membership_generation: membership.generation,
            previous_token_generation: previous_generation
          }.freeze
        end

        def expire_owner_invitations(now:, limit: 200, brand_id: nil, owner_identity_id: nil)
          OwnerInvitationRecord.transaction do
            scope = OwnerInvitationRecord.where(status: "pending").where("expires_at <= ?", now)
            scope = scope.where(brand_id:) if brand_id
            scope = scope.where(owner_identity_id:) if owner_identity_id
            scope.order(:expires_at, :id).limit(limit).lock.filter_map do |invitation|
              membership = BrandOwnerMembershipRecord.lock.find_by(
                owner_invitation_id: invitation.id,
                brand_id: invitation.brand_id,
                owner_identity_id: invitation.owner_identity_id,
                status: "invited"
              )
              next unless membership

              invitation.update!(status: "expired", updated_at: now)
              membership.update!(
                status: "revoked",
                ended_at: now,
                end_reason: "Owner invitation expired without acceptance",
                transition_actor_type: "system",
                transition_actor_id: invitation.id,
                updated_at: now
              )
              Snapshot::InvitationExpiration.new(
                invitation_id: invitation.id,
                brand_id: invitation.brand_id,
                owner_identity_id: invitation.owner_identity_id,
                membership_id: membership.id,
                expired_at: now
              )
            end
          end
        end

        def owner_credentials(owner_identity_id:)
          OwnerWebauthnCredentialRecord.where(owner_identity_id:).order(:created_at).map do |record|
            credential_snapshot(record)
          end
        end

        def workforce_users(organization_ids:, status: nil, limit: 500)
          scope = UserRecord.where(organization_id: organization_ids)
            .includes(:role_assignments).order(:organization_id, :username)
          scope = scope.where(status:) if status
          scope.limit(limit).map { |record| workforce_user_snapshot(record) }
        end

        def root_security(root_identity_id:)
          root = PlatformRootIdentityRecord.find(root_identity_id)
          {
            root: Snapshot::Root.new(
              id: root.id,
              email: root.email,
              display_name: root.display_name,
              status: root.status,
              activated_at: root.activated_at,
              security_version: root.security_version
            ),
            credentials: PlatformRootWebauthnCredentialRecord.where(
              platform_root_identity_id: root.id
            ).order(:created_at).map { |record| credential_snapshot(record) },
            sessions: PlatformRootAuthenticationSessionRecord.where(
              platform_root_identity_id: root.id
            ).order(created_at: :desc).limit(100).map { |record| session_snapshot(record) }
          }.freeze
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

        def pending_owner_invitation_count
          OwnerInvitationRecord.where(status: "pending").count
        end

        def active_owner_recipients(brand_id:)
          owner_ids = BrandOwnerMembershipRecord.where(brand_id:, status: "active")
            .pluck(:owner_identity_id)
          OwnerIdentityRecord.where(id: owner_ids).map { |record| owner_snapshot(record) }
        end

        def owner_recipients_for_memberships(membership_ids:, target_owner_identity_id: nil)
          owner_ids = BrandOwnerMembershipRecord.where(id: membership_ids).pluck(:owner_identity_id)
          owner_ids << target_owner_identity_id if target_owner_identity_id
          OwnerIdentityRecord.where(id: owner_ids.compact.uniq).map { |record| owner_snapshot(record) }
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

        def membership_snapshot(record)
          Snapshot::Membership.new(
            id: record.id,
            brand_id: record.brand_id,
            owner_identity: owner_snapshot(record.owner_identity),
            status: record.status,
            generation: record.generation,
            effective_from: record.effective_from,
            ended_at: record.ended_at,
            governance_policy_version: record.governance_policy_version,
            invitation: record.owner_invitation && invitation_snapshot(record.owner_invitation),
            created_at: record.created_at
          )
        end

        def invitation_snapshot(record)
          Snapshot::Invitation.new(
            id: record.id,
            brand_id: record.brand_id,
            owner_identity_id: record.owner_identity_id,
            email: record.email,
            status: record.status,
            token_generation: record.token_generation,
            expires_at: record.expires_at,
            created_at: record.created_at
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

        def workforce_user_snapshot(record)
          Snapshot::WorkforceUser.new(
            id: record.id,
            organization_id: record.organization_id,
            username: record.username,
            email: record.email,
            status: record.status,
            roles: record.role_assignments.map do |role|
              Snapshot::Role.new(
                id: role.id,
                role_code: role.role_code,
                brand_id: role.brand_id,
                branch_id: role.branch_id,
                effective_from: role.effective_from,
                effective_until: role.effective_end
              )
            end.freeze,
            updated_at: record.updated_at
          )
        end
      end
    end
  end
end
