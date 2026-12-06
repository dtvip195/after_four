module Identity
  module Infrastructure
    module Persistence
      class OwnerInvitationRecord < ApplicationRecord
        self.table_name = "owner_invitations"

        validates :brand_id, :owner_identity_id, :email, :token_digest, :status,
          :invited_by_type, :invited_by_id, :expires_at, presence: true
      end
    end
  end
end
