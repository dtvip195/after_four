module Identity
  module Infrastructure
    module Persistence
      class PlatformRootRecoveryCredentialRecord < ApplicationRecord
        self.table_name = "platform_root_recovery_credentials"

        belongs_to :platform_root_identity,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootIdentityRecord",
          inverse_of: :recovery_credentials

        validates :purpose, inclusion: { in: %w[pin_reset totp_recovery] }
        validates :status, inclusion: { in: %w[active revoked] }
        validates :verifier_digest, format: { with: /\A[0-9a-f]{64}\z/ }
      end
    end
  end
end
