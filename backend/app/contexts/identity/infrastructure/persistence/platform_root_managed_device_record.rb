module Identity
  module Infrastructure
    module Persistence
      class PlatformRootManagedDeviceRecord < ApplicationRecord
        self.table_name = "platform_root_managed_devices"

        has_many :authentication_sessions,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord",
          foreign_key: :platform_root_managed_device_id,
          inverse_of: :platform_root_managed_device,
          dependent: :restrict_with_exception

        belongs_to :registered_by_platform_root_identity,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootIdentityRecord",
          optional: true
        belongs_to :approved_by_platform_root_identity,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootIdentityRecord",
          optional: true
        belongs_to :revoked_by_platform_root_identity,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootIdentityRecord",
          optional: true

        validates :identity_digest, format: { with: /\A[0-9a-f]{64}\z/ }
        validates :label, :registered_at, presence: true
        validates :platform, inclusion: { in: %w[windows_server macos other_managed] }
        validates :status, inclusion: { in: %w[pending active revoked] }
        validates :approval_reason, :registered_by_platform_root_identity_id,
          :approved_by_platform_root_identity_id, presence: true, if: -> { status == "active" }
      end
    end
  end
end
