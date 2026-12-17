module AccessControl
  module Infrastructure
    module Adapters
      class ActiveRecordWorkforceBranchMembershipReader
        include Identity::Application::Ports::WorkforceBranchMembershipReader

        Membership = Persistence::WorkforceBranchMembershipRecord

        def initialize(branch_directory:, revision_access: Services::EffectiveRevisionAccess.new)
          @branch_directory = branch_directory
          @revision_access = revision_access
        end

        def active_for(user_id:, brand_id:)
          branches = branch_directory.active_branches(brand_id:).index_by { |branch| branch.fetch(:id) }
          Membership.where(user_id:, brand_id:, status: "active")
            .includes(
              permission_profile_revision: [ :permission_profile, :permission_grants,
                :report_permission_grants, :parent_permission_profile_revision ]
            )
            .filter_map do |membership|
              revision = membership.permission_profile_revision
              profile = revision.permission_profile
              branch = branches[membership.branch_id.to_s]
              next unless branch
              effective = revision_access.resolve(revision:, brand_id: membership.brand_id)
              next unless effective

              {
                id: membership.id,
                brand_id: membership.brand_id,
                branch_id: membership.branch_id,
                branch_name: branch.fetch(:name),
                branch_timezone_name: branch.fetch(:timezone_name),
                brand_name: branch.fetch(:brand_name, brand_id.to_s),
                permission_profile_revision_id: revision.id,
                permission_profile_name: profile.name,
                permission_profile_version: revision.version,
                role_key: effective.fetch(:role_key),
                capability_codes: effective.fetch(:capabilities)
              }.freeze
            end.sort_by { |membership| [ membership.fetch(:branch_name), membership.fetch(:branch_id) ] }
        end

        private

        attr_reader :branch_directory, :revision_access
      end
    end
  end
end
