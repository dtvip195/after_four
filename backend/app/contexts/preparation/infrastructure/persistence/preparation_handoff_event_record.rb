module Preparation
  module Infrastructure
    module Persistence
      class PreparationHandoffEventRecord < ApplicationRecord
        self.table_name = "preparation_handoff_events"
      end
    end
  end
end
