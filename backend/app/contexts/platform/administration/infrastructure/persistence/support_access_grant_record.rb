module Platform
  module Administration
    module Infrastructure
      module Persistence
        class SupportAccessGrantRecord < ApplicationRecord
          self.table_name = "platform_support_access_grants"

          validates :brand_id, :requested_by_root_id, :status, :business_justification,
            :starts_at, :expires_at, presence: true
        end
      end
    end
  end
end
