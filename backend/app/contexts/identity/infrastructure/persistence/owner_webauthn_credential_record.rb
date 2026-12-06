module Identity
  module Infrastructure
    module Persistence
      class OwnerWebauthnCredentialRecord < ApplicationRecord
        self.table_name = "owner_webauthn_credentials"

        belongs_to :owner_identity,
          class_name: "Identity::Infrastructure::Persistence::OwnerIdentityRecord",
          inverse_of: :credentials
        belongs_to :owner_recovery_grant,
          class_name: "Identity::Infrastructure::Persistence::OwnerRecoveryGrantRecord",
          optional: true

        validates :credential_id, :public_key, :nickname, presence: true
      end
    end
  end
end
