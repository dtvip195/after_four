module Identity
  module Infrastructure
    module Persistence
      class PlatformRootAuthenticationSessionRecord < ApplicationRecord
        self.table_name = "platform_root_authentication_sessions"

        belongs_to :platform_root_identity,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootIdentityRecord",
          inverse_of: :authentication_sessions
        belongs_to :authenticated_credential,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootWebauthnCredentialRecord",
          optional: true
        belongs_to :platform_root_managed_device,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord",
          inverse_of: :authentication_sessions,
          optional: true

        validates :secret_verifier_digest, :csrf_verifier_digest,
          format: { with: /\A[0-9a-f]{64}\z/ }
        validates :authenticated_at, :last_seen_at, :idle_expires_at, :absolute_expires_at,
          :security_version, presence: true
        validates :authentication_method, inclusion: { in: %w[legacy_webauthn pin_totp] }
      end
    end
  end
end
