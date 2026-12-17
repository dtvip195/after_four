module AccessControl
  module Infrastructure
    module Adapters
      class ActiveRecordOwnerBranchAuthority
        include Application::Ports::OwnerBranchAuthority

        def initialize(identity_authority:, branch_directory:)
          @identity_authority = identity_authority
          @branch_directory = branch_directory
        end

        def resolve(owner_identity_id:, session_id:, security_version:, brand_id:,
          owner_brand_assignment_id:, branch_id:, capability_code:)
          return unless Domain::PermissionCatalogue.capability?(capability_code)

          return unless identity_authority.owner_current?(
            owner_identity_id:, session_id:, security_version:, brand_id:,
            owner_brand_assignment_id:, branch_id:
          )
          branch = branch_directory.active_branch(brand_id:, branch_id:)
          return unless branch

          {
            brand_id:,
            branch_id: branch.fetch(:id),
            owner_brand_assignment_id:,
            granted_capabilities: Domain::RoleCatalogue.owner_capabilities
          }.freeze
        end

        private

        attr_reader :identity_authority, :branch_directory
      end
    end
  end
end
