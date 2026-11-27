module Platform
  module AuditEvidence
    module Infrastructure
      module Persistence
        class Record < ActiveRecord::Base
          self.abstract_class = true
        end
      end
    end
  end
end
