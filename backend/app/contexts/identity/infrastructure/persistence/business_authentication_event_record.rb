module Identity
  module Infrastructure
    module Persistence
      class BusinessAuthenticationEventRecord < ApplicationRecord
        self.table_name = "business_authentication_events"
        self.record_timestamps = false

        validates :user_id, :organization_id, :action, :target_type,
          :target_reference, :outcome, :occurred_at, :created_at, presence: true
      end
    end
  end
end
