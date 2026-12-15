module AccessControl
  module Infrastructure
    module Persistence
      class PermissionProfileRevisionRecord < ApplicationRecord
        self.table_name = "permission_profile_revisions"

        belongs_to :permission_profile,
          class_name: "AccessControl::Infrastructure::Persistence::PermissionProfileRecord",
          inverse_of: :revisions
        has_many :permission_grants,
          class_name: "AccessControl::Infrastructure::Persistence::PermissionGrantRecord",
          foreign_key: :permission_profile_revision_id,
          inverse_of: :permission_profile_revision,
          dependent: :restrict_with_exception
        has_many :report_permission_grants,
          class_name: "AccessControl::Infrastructure::Persistence::ReportPermissionGrantRecord",
          foreign_key: :permission_profile_revision_id,
          inverse_of: :permission_profile_revision,
          dependent: :restrict_with_exception

        validates :brand_id, :version, :status, :created_by_owner_identity_id, presence: true
        validates :status, inclusion: { in: %w[draft published superseded] }
        validates :version, numericality: { only_integer: true, greater_than: 0 }
      end
    end
  end
end
