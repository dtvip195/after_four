module Identity
  module Infrastructure
    module Persistence
      class BrandOwnerMembershipRecord < ApplicationRecord
        self.table_name = "brand_owner_memberships"

        belongs_to :owner_identity,
          class_name: "Identity::Infrastructure::Persistence::OwnerIdentityRecord",
          inverse_of: :memberships
        belongs_to :owner_invitation,
          class_name: "Identity::Infrastructure::Persistence::OwnerInvitationRecord",
          optional: true

        validates :brand_id, :owner_identity_id, :status, :generation,
          :governance_policy_version, :transition_actor_type, :transition_actor_id, presence: true
        validates :status, inclusion: { in: %w[invited active suspended departed revoked] }
        validates :suspended_at, presence: true, if: -> { status == "suspended" }
      end
    end
  end
end
