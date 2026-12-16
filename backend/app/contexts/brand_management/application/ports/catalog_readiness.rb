module BrandManagement
  module Application
    module Ports
      module CatalogReadiness
        def published?(brand_id:, branch_id:)
          raise NotImplementedError
        end

        def availability_configured?(brand_id:, branch_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
