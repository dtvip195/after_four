module Identity
  module Infrastructure
    module Persistence
      class UserEmployeeLinkRecord < ApplicationRecord
        self.table_name = "user_employee_links"

        belongs_to :user,
          class_name: "Identity::Infrastructure::Persistence::UserRecord",
          inverse_of: :user_employee_links

        validates :organization_id, :employee_id, :effective_from,
          :owner_approval_reference, :approved_by_user_id, presence: true

        def effective_end
          [ effective_until, terminated_at ].compact.min
        end
      end
    end
  end
end
