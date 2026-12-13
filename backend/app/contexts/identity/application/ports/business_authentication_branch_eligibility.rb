module Identity
  module Application
    module Ports
      module BusinessAuthenticationBranchEligibility
        def active?(branch_id:, organization_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
