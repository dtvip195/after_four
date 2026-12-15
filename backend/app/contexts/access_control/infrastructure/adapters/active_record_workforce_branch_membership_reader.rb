module AccessControl
  module Infrastructure
    module Adapters
      class ActiveRecordWorkforceBranchMembershipReader
        include Identity::Application::Ports::WorkforceBranchMembershipReader

        Membership = Persistence::WorkforceBranchMembershipRecord

        def active_for(user_id:, brand_id:)
          Membership.where(user_id:, brand_id:, status: "active")
            .includes(
              branch: :brand,
              permission_profile_revision: [ :permission_profile, :permission_grants ]
            )
            .order("branches.name")
            .filter_map do |membership|
              revision = membership.permission_profile_revision
              profile = revision.permission_profile
              next unless %w[published superseded].include?(revision.status)
              next unless profile.status == "active"
              next unless membership.branch.platform_status == "active"

              {
                id: membership.id,
                brand_id: membership.brand_id,
                branch_id: membership.branch_id,
                branch_name: membership.branch.name,
                branch_timezone_name: membership.branch.timezone_name,
                brand_name: membership.branch.brand.name,
                permission_profile_revision_id: revision.id,
                permission_profile_name: profile.name,
                permission_profile_version: revision.version,
                capability_codes: revision.permission_grants.map(&:capability_code).sort
              }.freeze
            end
        end
      end
    end
  end
end
