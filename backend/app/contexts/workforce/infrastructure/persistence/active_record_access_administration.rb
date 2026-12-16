require "securerandom"

module Workforce
  module Infrastructure
    module Persistence
      class ActiveRecordAccessAdministration
        include Application::Ports::AccessAdministration

        Snapshot = Application::Contracts::AccessAdministrationSnapshot

        def invitations(brand_id:, limit: 200)
          AccessInvitationRecord.where(brand_id:).order(created_at: :desc).limit(limit).map do |record|
            invitation_snapshot(record)
          end
        end

        def create_invitation(attributes:)
          invitation_snapshot(AccessInvitationRecord.create!(attributes))
        end

        def invitation_by_token_digest(token_digest:, active_at:, lock: false)
          scope = lock ? AccessInvitationRecord.lock : AccessInvitationRecord
          record = scope.find_by(
            token_digest:,
            status: "pending",
            expires_at: active_at..
          )
          record && invitation_snapshot(record)
        end

        def accept_invitation(id:, user_id:, membership_id:, now:)
          record = AccessInvitationRecord.lock.find(id)
          record.update!(
            status: "accepted",
            accepted_at: now,
            created_user_id: user_id,
            created_membership_id: membership_id
          )
          invitation_snapshot(record)
        end

        def create_employee(brand_id:)
          EmployeeRecord.create!(brand_id:).id
        end

        def create_primary_assignment(brand_id:, employee_id:, branch_id:,
          owner_assignment_id:, now:)
          EmployeeBranchAssignmentRecord.create!(
            brand_id:,
            employee_id:,
            branch_id:,
            assignment_kind: "primary",
            effective_from: now,
            reason: "Accepted Brand Owner workforce invitation",
            owner_approval_reference: SecureRandom.uuid,
            approved_by_actor_reference: owner_assignment_id
          )
        end

        def cancel_invitation(id:, brand_id:, now:)
          record = AccessInvitationRecord.lock.find_by(id:, brand_id:, status: "pending")
          return unless record

          record.update!(status: "revoked", revoked_at: now)
          invitation_snapshot(record)
        end

        def expire_invitations(now:)
          AccessInvitationRecord.where(status: "pending").where("expires_at <= ?", now)
            .update_all(status: "expired", updated_at: now)
        end

        def delegations(brand_id:, limit: 200)
          InvitationDelegationRecord.where(brand_id:).order(created_at: :desc).limit(limit).map do |record|
            delegation_snapshot(record)
          end
        end

        def delegation(id:, manager_user_id:, brand_id:, active_at:, lock: false)
          scope = lock ? InvitationDelegationRecord.lock : InvitationDelegationRecord
          record = scope.find_by(
            id:,
            manager_user_id:,
            brand_id:,
            status: "active",
            expires_at: active_at..
          )
          record && delegation_snapshot(record)
        end

        def create_delegation(attributes:)
          delegation_snapshot(InvitationDelegationRecord.create!(attributes))
        end

        def revoke_delegation(id:, brand_id:, reason:, now:)
          record = InvitationDelegationRecord.lock.find_by(id:, brand_id:, status: "active")
          return unless record

          record.update!(status: "revoked", revoked_at: now, revocation_reason: reason)
          delegation_snapshot(record)
        end

        def expire_delegations(now:)
          InvitationDelegationRecord.where(status: "active").where("expires_at <= ?", now)
            .update_all(status: "expired", updated_at: now)
        end

        def terminate_assignments(brand_id:, employee_ids:, approval_reference:,
          actor_reference:, now:)
          EmployeeBranchAssignmentRecord.where(
            brand_id:,
            employee_id: employee_ids,
            terminated_at: nil
          ).where("effective_from <= ? AND (effective_until IS NULL OR effective_until > ?)", now, now)
            .find_each do |assignment|
              assignment.update!(
                terminated_at: now,
                termination_approval_reference: approval_reference,
                ended_by_actor_reference: actor_reference
              )
            end
        end

        private

        def invitation_snapshot(record)
          Snapshot::Invitation.new(
            id: record.id,
            brand_id: record.brand_id,
            branch_id: record.branch_id,
            classification: record.classification,
            permission_profile_revision_id: record.permission_profile_revision_id,
            email: record.email,
            username: record.username,
            status: record.status,
            expires_at: record.expires_at,
            accepted_at: record.accepted_at,
            issued_by_user_id: record.issued_by_user_id,
            invitation_delegation_id: record.invitation_delegation_id,
            invited_by_owner_brand_assignment_id: record.invited_by_owner_brand_assignment_id,
            created_at: record.created_at
          )
        end

        def delegation_snapshot(record)
          Snapshot::Delegation.new(
            id: record.id,
            brand_id: record.brand_id,
            branch_id: record.branch_id,
            manager_user_id: record.manager_user_id,
            permission_profile_revision_id: record.permission_profile_revision_id,
            status: record.status,
            granted_by_owner_brand_assignment_id: record.granted_by_owner_brand_assignment_id,
            expires_at: record.expires_at,
            revoked_at: record.revoked_at,
            created_at: record.created_at
          )
        end
      end
    end
  end
end
