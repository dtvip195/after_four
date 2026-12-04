module Preparation
  module Infrastructure
    module Persistence
      class DispatchQuarantineRecord < ApplicationRecord
        self.table_name = "preparation_dispatch_quarantines"
      end
    end
  end
end
