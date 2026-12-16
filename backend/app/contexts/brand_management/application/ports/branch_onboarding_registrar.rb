module BrandManagement
  module Application
    module Ports
      class BranchOnboardingRegistrar
        def register(branch_id:, brand_id:, owner_identity_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
