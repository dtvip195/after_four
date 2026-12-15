module AccessControl
  module Infrastructure
    module Persistence
      class WorkforceBranchMembershipRecord < ApplicationRecord
        self.table_name = "workforce_branch_memberships"

        belongs_to :user,
          class_name: "Identity::Infrastructure::Persistence::UserRecord"
        belongs_to :branch,
          class_name: "BrandManagement::Infrastructure::Persistence::BranchRecord"
        belongs_to :permission_profile_revision,
          class_name: "AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord"

        validates :brand_id, :assigned_at, :assigned_by_owner_identity_id, :status, presence: true
        validates :status, inclusion: { in: %w[active suspended ended] }
      end
    end
  end
end
