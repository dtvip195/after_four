module Preparation
  module Infrastructure
    module Persistence
      class RemakeRecord < ApplicationRecord
        self.table_name = "preparation_remakes"
      end
    end
  end
end
