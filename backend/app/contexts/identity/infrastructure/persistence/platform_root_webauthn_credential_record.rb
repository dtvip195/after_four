module Identity
  module Infrastructure
    module Persistence
      class PlatformRootWebauthnCredentialRecord < ApplicationRecord
        self.table_name = "platform_root_webauthn_credentials"

        belongs_to :platform_root_identity,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootIdentityRecord",
          inverse_of: :credentials
        belongs_to :recovery_request,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootRecoveryRequestRecord",
          optional: true

        validates :credential_id, :public_key, :nickname, presence: true
        validates :sign_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
      end
    end
  end
end
