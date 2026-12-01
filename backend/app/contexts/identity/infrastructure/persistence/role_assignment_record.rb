module Identity
  module Infrastructure
    module Persistence
      class RoleAssignmentRecord < ApplicationRecord
        self.table_name = "role_assignments"

        belongs_to :user,
          class_name: "Identity::Infrastructure::Persistence::UserRecord",
          inverse_of: :role_assignments

        validates :organization_id, :role_code, :effective_from,
          :owner_approval_reference, :approved_by_user_id, presence: true
        validates :role_code, inclusion: { in: Domain::ValueObjects::RoleCode.all.map(&:value) }

        def effective_end
          [ effective_until, terminated_at ].compact.min
        end
      end
    end
  end
end
