module Identity
  module Infrastructure
    module Persistence
      class PlatformRootRecoveryRequestRecord < ApplicationRecord
        self.table_name = "platform_root_recovery_requests"

        belongs_to :platform_root_identity,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootIdentityRecord"
        belongs_to :recovery_material,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootRecoveryMaterialRecord"
        has_many :approvals,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootRecoveryApprovalRecord",
          foreign_key: :recovery_request_id,
          inverse_of: :recovery_request,
          dependent: :restrict_with_exception

        validates :status, :reason, :available_at, presence: true
        validates :status,
          inclusion: { in: %w[pending approved ready completed cancelled denied] }
      end
    end
  end
end
