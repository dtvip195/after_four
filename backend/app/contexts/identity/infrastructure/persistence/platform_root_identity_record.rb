module Identity
  module Infrastructure
    module Persistence
      class PlatformRootIdentityRecord < ApplicationRecord
        self.table_name = "platform_root_identities"

        has_many :credentials,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootWebauthnCredentialRecord",
          foreign_key: :platform_root_identity_id,
          inverse_of: :platform_root_identity,
          dependent: :restrict_with_exception
        has_many :authentication_sessions,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord",
          foreign_key: :platform_root_identity_id,
          inverse_of: :platform_root_identity,
          dependent: :restrict_with_exception
        has_many :recovery_materials,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootRecoveryMaterialRecord",
          foreign_key: :platform_root_identity_id,
          dependent: :restrict_with_exception
        has_many :recovery_requests,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootRecoveryRequestRecord",
          foreign_key: :platform_root_identity_id,
          dependent: :restrict_with_exception

        validates :email, :display_name, :webauthn_user_handle, :status, presence: true
        validates :status, inclusion: { in: %w[pending_bootstrap active recovery_locked suspended] }
      end
    end
  end
end
