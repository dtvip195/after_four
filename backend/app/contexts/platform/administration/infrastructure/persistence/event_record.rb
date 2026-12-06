module Platform
  module Administration
    module Infrastructure
      module Persistence
        class EventRecord < ApplicationRecord
          self.table_name = "platform_administration_events"

          validates :actor_type, :action, :outcome, :correlation_id, :occurred_at, :recorded_at,
            presence: true
        end
      end
    end
  end
end
