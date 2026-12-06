module Workforce
  module Infrastructure
    module Persistence
      class InvitationDelegationRecord < ApplicationRecord
        self.table_name = "workforce_invitation_delegations"

        validates :brand_id, :organization_id, :branch_id, :manager_user_id,
          :granted_by_membership_id, :status, :expires_at, presence: true
        validates :status, inclusion: { in: %w[active revoked expired] }
      end
    end
  end
end
