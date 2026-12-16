module BrandManagement
  module Infrastructure
    module Persistence
      class BranchOperationalProfileRecord < ApplicationRecord
        self.table_name = "branch_operational_profiles"
      end
    end
  end
end
