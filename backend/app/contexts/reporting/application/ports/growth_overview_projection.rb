module Reporting
  module Application
    module Ports
      module GrowthOverviewProjection
        def call(branch_ids:, brand_ids:)
          raise NotImplementedError
        end
      end
    end
  end
end
