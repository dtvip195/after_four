module AccessControl
  module Application
    module Ports
      module OwnerBranchAuthority
        def resolve(owner_identity_id:, session_id:, security_version:, brand_id:,
          owner_brand_assignment_id:, branch_id:, capability_code:)
          raise NotImplementedError
        end
      end
    end
  end
end
