module Operations
  module Infrastructure
    module Persistence
      class PrintJobRecord < ApplicationRecord
        self.table_name = "operations_print_jobs"
      end
    end
  end
end
