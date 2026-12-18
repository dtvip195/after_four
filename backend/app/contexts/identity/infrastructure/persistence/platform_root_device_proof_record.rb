module Identity
  module Infrastructure
    module Persistence
      class PlatformRootDeviceProofRecord < ApplicationRecord
        self.table_name = "platform_root_device_proofs"

        belongs_to :platform_root_managed_device,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord"

        validates :nonce_digest, :request_fingerprint,
          format: { with: /\A[0-9a-f]{64}\z/ }
        validates :issued_at, :expires_at, :consumed_at, presence: true
      end
    end
  end
end
