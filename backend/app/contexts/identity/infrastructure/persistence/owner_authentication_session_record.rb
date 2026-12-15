module Identity
  module Infrastructure
    module Persistence
      class OwnerAuthenticationSessionRecord < ApplicationRecord
        self.table_name = "owner_authentication_sessions"

        belongs_to :owner_identity,
          class_name: "Identity::Infrastructure::Persistence::OwnerIdentityRecord"
        belongs_to :authenticated_credential,
          class_name: "Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord",
          optional: true
        belongs_to :owner_brand_assignment,
          class_name: "Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord",
          optional: true

        validates :owner_identity_id, :secret_verifier_digest,
          :csrf_verifier_digest, :authenticated_at, :last_seen_at, :idle_expires_at,
          :absolute_expires_at, :security_version, presence: true
        validates :authentication_method, inclusion: { in: %w[legacy_webauthn password] }
      end
    end
  end
end
