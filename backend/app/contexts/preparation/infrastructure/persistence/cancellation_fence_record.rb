module Preparation
  module Infrastructure
    module Persistence
      class CancellationFenceRecord < ApplicationRecord
        self.table_name = "preparation_cancellation_fences"
      end
    end
  end
end
