module Identity
  module Infrastructure
    module Persistence
      class PlatformRootRecoveryApprovalRecord < ApplicationRecord
        self.table_name = "platform_root_recovery_approvals"

        belongs_to :recovery_request,
          class_name: "Identity::Infrastructure::Persistence::PlatformRootRecoveryRequestRecord",
          inverse_of: :approvals

        validates :custodian_label, :decision, :approval_reference_digest, :decided_at,
          presence: true
        validates :decision, inclusion: { in: %w[approve deny] }
      end
    end
  end
end
