module Identity
  module Application
    module Ports
      module WorkforceBranchMembershipReader
        def active_for(user_id:, brand_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
