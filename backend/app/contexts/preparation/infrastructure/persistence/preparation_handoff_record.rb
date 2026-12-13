module Preparation
  module Infrastructure
    module Persistence
      class PreparationHandoffRecord < ApplicationRecord
        self.table_name = "preparation_handoffs"
      end
    end
  end
end
