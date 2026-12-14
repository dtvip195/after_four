module Orders
  module Application
    module Ports
      module GrowthMetricsReadModel
        Fact = Data.define(
          :id,
          :branch_id,
          :status,
          :gross_sales_vnd,
          :loyalty_redemption_vnd
        )
        Batch = Data.define(:facts, :next_cursor)

        def fetch(branch_ids:, after_id:, limit:)
          raise NotImplementedError
        end
      end
    end
  end
end
