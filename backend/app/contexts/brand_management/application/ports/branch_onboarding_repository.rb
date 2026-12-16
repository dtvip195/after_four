module BrandManagement
  module Application
    module Ports
      module BranchOnboardingRepository
        def create(**)
          raise NotImplementedError
        end

        def list(brand_id:)
          raise NotImplementedError
        end

        def find(branch_id:, brand_id:, lock: false)
          raise NotImplementedError
        end

        def update(id:, expected_version:, attributes:)
          raise NotImplementedError
        end
      end
    end
  end
end
