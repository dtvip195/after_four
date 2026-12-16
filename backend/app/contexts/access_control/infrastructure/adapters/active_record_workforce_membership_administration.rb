module AccessControl
  module Infrastructure
    module Adapters
      class ActiveRecordWorkforceMembershipAdministration
        include Identity::Application::Ports::WorkforceMembershipAdministration

        Membership = Persistence::WorkforceBranchMembershipRecord
        Snapshot = Identity::Application::Contracts::AdministrationSnapshot

        def for_users(user_ids:)
          records = Membership.where(user_id: user_ids)
            .includes(permission_profile_revision: :permission_profile)
            .order(:assigned_at, :id)

          records.group_by(&:user_id).transform_values do |memberships|
            memberships.map { |membership| snapshot(membership) }.freeze
          end.freeze
        end

        def active_capability?(user_id:, brand_id:, branch_id:, capability_code:)
          Membership.joins(permission_profile_revision: :permission_grants).where(
            user_id:,
            brand_id:,
            branch_id:,
            status: "active",
            permission_grants: { capability_code: }
          ).exists?
        end

        def end_for_user(user_id:, brand_id:, statuses:, ended_at:, end_reason:)
          Membership.where(user_id:, brand_id:, status: statuses).update_all(
            status: "ended",
            ended_at:,
            end_reason:,
            updated_at: ended_at
          )
        end

        def create(brand_id:, branch_id:, user_id:, permission_profile_revision_id:,
          assigned_at:, assigned_by_owner_identity_id:)
          Membership.create!(
            user_id:,
            brand_id:,
            branch_id:,
            permission_profile_revision_id:,
            status: "active",
            assigned_at:,
            assigned_by_owner_identity_id:
          ).id
        end

        private

        def snapshot(membership)
          revision = membership.permission_profile_revision
          Snapshot::Membership.new(
            id: membership.id,
            brand_id: membership.brand_id,
            branch_id: membership.branch_id,
            permission_profile_revision_id: revision.id,
            permission_profile_name: revision.permission_profile.name,
            permission_profile_version: revision.version,
            status: membership.status,
            assigned_at: membership.assigned_at,
            ended_at: membership.ended_at
          )
        end
      end
    end
  end
end
