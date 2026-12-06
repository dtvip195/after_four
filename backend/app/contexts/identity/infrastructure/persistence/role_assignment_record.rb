module Identity
  module Infrastructure
    module Persistence
      class RoleAssignmentRecord < ApplicationRecord
        self.table_name = "role_assignments"

        belongs_to :user,
          class_name: "Identity::Infrastructure::Persistence::UserRecord",
          inverse_of: :role_assignments

        validates :organization_id, :role_code, :effective_from,
          :owner_approval_reference, presence: true
        validate :exactly_one_approver
        validates :role_code, inclusion: { in: Domain::ValueObjects::RoleCode.all.map(&:value) }

        def effective_end
          [ effective_until, terminated_at ].compact.min
        end

        private

        def exactly_one_approver
          values = [ approved_by_user_id, approved_by_owner_membership_id ].compact
          errors.add(:base, "must have exactly one approval actor") unless values.one?
        end
      end
    end
  end
end
