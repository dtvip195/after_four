module Identity
  module Application
    module Ports
      module OwnerSessionBranchContext
        def select(context:, branch_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
