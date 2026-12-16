module Workforce
  module Infrastructure
    module Persistence
      class InvitationDelegationRecord < ApplicationRecord
        self.table_name = "workforce_invitation_delegations"

        validates :brand_id, :branch_id, :manager_user_id,
          :permission_profile_revision_id, :granted_by_owner_brand_assignment_id, :status, :expires_at,
          presence: true
        validates :status, inclusion: { in: %w[active revoked expired] }
      end
    end
  end
end
