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

        validates :identity_digest, format: { with: /\A[0-9a-f]{64}\z/ }
        validates :label, :registered_at, presence: true
        validates :platform, inclusion: { in: %w[windows_server macos other_managed] }
        validates :status, inclusion: { in: %w[pending active revoked] }
      end
    end
  end
end
