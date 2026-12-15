module Identity
  module Infrastructure
    module Persistence
      class PlatformRootRecoveryCeremonyRecord < ApplicationRecord
        self.table_name = "platform_root_recovery_ceremonies"

        belongs_to :platform_root_identity,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootIdentityRecord",
          inverse_of: :pin_totp_recovery_ceremonies
        belongs_to :recovery_credential,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootRecoveryCredentialRecord"

        encrypts :pending_totp_secret

        validates :purpose, inclusion: { in: %w[pin_reset totp_recovery] }
        validates :status, inclusion: { in: %w[pending completed cancelled expired] }
        validates :token_digest, format: { with: /\A[0-9a-f]{64}\z/ }
      end
    end
  end
end
