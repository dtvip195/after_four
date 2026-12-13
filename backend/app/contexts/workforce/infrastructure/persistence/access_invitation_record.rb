module Workforce
  module Infrastructure
    module Persistence
      class AccessInvitationRecord < ApplicationRecord
        self.table_name = "workforce_access_invitations"

        validates :brand_id, :organization_id, :branch_id, :invited_by_membership_id,
          :role_code, :email, :username, :token_digest, :status, :expires_at, presence: true
        validates :role_code, inclusion: { in: %w[owner branch_manager staff] }
        validates :status, inclusion: { in: %w[pending accepted expired revoked] }
        validate :delegated_actor_pair

        private

        def delegated_actor_pair
          return if issued_by_user_id.present? == invitation_delegation_id.present?

          errors.add(:base, "delegated invitation requires both actor and delegation evidence")
        end
      end
    end
  end
end
