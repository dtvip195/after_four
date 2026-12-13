module Catalog
  module Infrastructure
    module Persistence
      class BranchAvailabilityEventRecord < ApplicationRecord
        self.table_name = "catalog_branch_availability_events"
      end
    end
  end
end
