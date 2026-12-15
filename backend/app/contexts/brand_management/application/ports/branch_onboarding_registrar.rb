module BrandManagement
  module Application
    module Ports
      class BranchOnboardingRegistrar
        def register(branch:, owner_identity_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
