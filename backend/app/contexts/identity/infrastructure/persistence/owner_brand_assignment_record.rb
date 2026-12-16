module Identity
  module Infrastructure
    module Persistence
      class OwnerBrandAssignmentRecord < ApplicationRecord
        self.table_name = "owner_brand_assignments"

        belongs_to :owner_identity,
          class_name: "Identity::Infrastructure::Persistence::OwnerIdentityRecord",
          inverse_of: :brand_assignment
        belongs_to :brand,
          class_name: "BrandManagement::Infrastructure::Persistence::BrandRecord"

        validates :status, inclusion: { in: %w[active suspended ended] }
        validates :assigned_by_type,
          inclusion: { in: %w[platform_root owner_governance system_migration] }
      end
    end
  end
end
