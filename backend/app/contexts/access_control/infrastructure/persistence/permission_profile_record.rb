module AccessControl
  module Infrastructure
    module Persistence
      class PermissionProfileRecord < ApplicationRecord
        self.table_name = "permission_profiles"

        has_many :revisions,
          class_name: "AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord",
          foreign_key: :permission_profile_id,
          inverse_of: :permission_profile,
          dependent: :restrict_with_exception

        validates :brand_id, :name, :description, :status, presence: true
        validates :status, inclusion: { in: %w[draft active archived] }
      end
    end
  end
end
