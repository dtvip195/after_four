module AccessControl
  module Application
    module Ports
      module BranchPermissionAuthority
        def resolve(user_id:, session_id:, security_version:, brand_id:, membership_id:,
          branch_id:, capability_code:)
          raise NotImplementedError
        end

        def effective_access(user_id:, session_id:, security_version:, brand_id:, membership_id:,
          branch_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
