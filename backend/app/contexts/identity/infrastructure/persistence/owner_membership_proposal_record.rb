module Identity
  module Infrastructure
    module Persistence
      class OwnerMembershipProposalRecord < ApplicationRecord
        self.table_name = "owner_membership_proposals"

        belongs_to :governance_policy,
          class_name: "Identity::Infrastructure::Persistence::OwnerGovernancePolicyRecord"

        validates :brand_id, :target_owner_identity_id, :action, :status,
          :governance_policy_id, :policy_version, :decision_rule, :proposed_by_type,
          :proposed_by_id, :reason, :correlation_id, :expires_at, presence: true
        validates :approval_threshold,
          numericality: { only_integer: true, greater_than_or_equal_to: 0 }
        validates :action,
          inclusion: { in: %w[add depart suspend emergency_suspend remove restore] }
        validates :status,
          inclusion: { in: %w[pending awaiting_root scheduled under_review executed approved
            rejected expired cancelled superseded] }
      end
    end
  end
end
