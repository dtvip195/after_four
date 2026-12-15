module AccessControl
  module Infrastructure
    module Persistence
      class PermissionGrantRecord < ApplicationRecord
        self.table_name = "permission_grants"

        belongs_to :permission_profile_revision,
          class_name: "AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord",
          inverse_of: :permission_grants

        validates :capability_code, format: { with: /\A[a-z][a-z0-9_.:-]{2,119}\z/ }
      end
    end
  end
end
