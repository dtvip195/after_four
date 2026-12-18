module Identity
  module Application
    module Ports
      module OwnerSessionBranchContext
        def state(context:)
          raise NotImplementedError
        end

        def select(context:, branch_id:, expected_version:)
          raise NotImplementedError
        end
      end
    end
  end
end
