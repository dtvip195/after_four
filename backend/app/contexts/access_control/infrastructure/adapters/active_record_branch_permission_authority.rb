module AccessControl
  module Infrastructure
    module Adapters
      class ActiveRecordBranchPermissionAuthority
        include Application::Ports::BranchPermissionAuthority

        Membership = Persistence::WorkforceBranchMembershipRecord

        def initialize(identity_authority:, branch_directory:,
          revision_access: Services::EffectiveRevisionAccess.new)
          @identity_authority = identity_authority
          @branch_directory = branch_directory
          @revision_access = revision_access
        end

        def resolve(user_id:, session_id:, security_version:, brand_id:, membership_id:,
          branch_id:, capability_code:)
          evidence = effective_access(
            user_id:,
            session_id:,
            security_version:,
            brand_id:,
            membership_id:,
            branch_id:
          )
          return unless evidence
          return unless evidence.fetch(:granted_capabilities).include?(capability_code)
          evidence.except(:revision_ids)
        end

        def effective_access(user_id:, session_id:, security_version:, brand_id:, membership_id:,
          branch_id:)
          return unless identity_authority.workforce_current?(
            user_id:, session_id:, security_version:, brand_id:, membership_id:
          )

          membership = Membership.includes(
            permission_profile_revision: :permission_profile
          ).find_by(
            id: membership_id,
            user_id:,
            brand_id:,
            branch_id:,
            status: "active"
          )
          return unless membership
          branch = branch_directory.active_branch(brand_id:, branch_id:)
          return unless branch

          revision = membership.permission_profile_revision
          effective = revision_access.resolve(revision:, brand_id:)
          return unless effective

          {
            brand_id: branch.fetch(:brand_id),
            branch_id: membership.branch_id,
            membership_id: membership.id,
            role_key: effective.fetch(:role_key),
            granted_capabilities: effective.fetch(:capabilities),
            revision_ids: effective.fetch(:revision_ids)
          }.freeze
        end

        private

        attr_reader :identity_authority, :branch_directory, :revision_access
      end
    end
  end
end
