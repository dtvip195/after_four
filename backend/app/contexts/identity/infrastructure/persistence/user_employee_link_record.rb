module Identity
  module Infrastructure
    module Persistence
      class UserEmployeeLinkRecord < ApplicationRecord
        self.table_name = "user_employee_links"

        belongs_to :user,
          class_name: "Identity::Infrastructure::Persistence::UserRecord",
          inverse_of: :user_employee_links

        validates :organization_id, :employee_id, :effective_from,
          :owner_approval_reference, presence: true
        validate :exactly_one_approver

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
