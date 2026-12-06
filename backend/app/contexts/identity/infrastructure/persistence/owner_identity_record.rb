module Identity
  module Infrastructure
    module Persistence
      class OwnerIdentityRecord < ApplicationRecord
        self.table_name = "owner_identities"

        has_many :credentials,
          class_name: "Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord",
          foreign_key: :owner_identity_id,
          inverse_of: :owner_identity,
          dependent: :restrict_with_exception
        has_many :memberships,
          class_name: "Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord",
          foreign_key: :owner_identity_id,
          inverse_of: :owner_identity,
          dependent: :restrict_with_exception
        has_many :authentication_sessions,
          class_name: "Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord",
          foreign_key: :owner_identity_id,
          dependent: :restrict_with_exception
        has_many :recovery_grants,
          class_name: "Identity::Infrastructure::Persistence::OwnerRecoveryGrantRecord",
          foreign_key: :owner_identity_id,
          dependent: :restrict_with_exception

        validates :email, :display_name, :webauthn_user_handle, :status, presence: true
        validates :status, inclusion: { in: %w[invited active suspended revoked] }
      end
    end
  end
end
