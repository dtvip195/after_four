module Identity
  module Infrastructure
    module Persistence
      class OwnerRecoveryGrantRecord < ApplicationRecord
        self.table_name = "owner_recovery_grants"

        belongs_to :owner_identity,
          class_name: "Identity::Infrastructure::Persistence::OwnerIdentityRecord"
        belongs_to :membership_proposal,
          class_name: "Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord",
          optional: true

        validates :token_digest, :status, :expires_at, :authorized_by_root_id, :reason,
          presence: true
        validates :status, inclusion: { in: %w[ready completed revoked expired] }
      end
    end
  end
end
