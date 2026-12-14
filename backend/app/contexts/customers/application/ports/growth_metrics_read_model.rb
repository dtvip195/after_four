module Customers
  module Application
    module Ports
      module GrowthMetricsReadModel
        Result = Data.define(
          :profiles_created_by_branch,
          :active_customers,
          :open_privacy_cases
        )

        def call(branch_ids:, organization_ids:)
          raise NotImplementedError
        end
      end
    end
  end
end
