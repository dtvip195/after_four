module Identity
  module Infrastructure
    module Persistence
      class PlatformRootRecoveryMaterialRecord < ApplicationRecord
        self.table_name = "platform_root_recovery_materials"

        validates :platform_root_identity_id, :code_digest, :custodian_label, :status, presence: true
        validates :status, inclusion: { in: %w[active consumed revoked] }
      end
    end
  end
end
