module Operations
  module Infrastructure
    module Persistence
      class PrintJobEventRecord < ApplicationRecord
        self.table_name = "operations_print_job_events"
      end
    end
  end
end
