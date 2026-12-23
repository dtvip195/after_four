module BrandManagement
  module Application
    module Ports
      module OwnerBrandDirectory
        def list_branches(brand_id:)
          raise NotImplementedError
        end

        def dashboard_summary(brand_id:)
          raise NotImplementedError
        end

        def lock_brand(brand_id:)
          raise NotImplementedError
        end

        def create_branch(brand_id:, name:, timezone_name:)
          raise NotImplementedError
        end

        def transition_branch(brand_id:, id:, status:, expected_version: nil)
          raise NotImplementedError
        end

        def update_branch(brand_id:, id:, name:, timezone_name:, expected_version:)
          raise NotImplementedError
        end
      end
    end
  end
end
