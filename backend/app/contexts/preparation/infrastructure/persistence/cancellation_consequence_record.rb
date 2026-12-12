module Preparation
  module Infrastructure
    module Persistence
      class CancellationConsequenceRecord < ApplicationRecord
        self.table_name = "preparation_cancellation_consequences"
      end
    end
  end
end
