module Workforce
  module Infrastructure
    module Persistence
      class AccessInvitationRecord < ApplicationRecord
        self.table_name = "workforce_access_invitations"

        validates :brand_id, :branch_id, :invited_by_owner_brand_assignment_id,
          :classification, :permission_profile_revision_id, :email, :username, :token_digest, :status,
          :expires_at, presence: true
        validates :classification, inclusion: { in: %w[manager staff] }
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
