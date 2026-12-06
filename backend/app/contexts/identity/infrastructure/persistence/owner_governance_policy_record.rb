module Identity
  module Infrastructure
    module Persistence
      class OwnerGovernancePolicyRecord < ApplicationRecord
        self.table_name = "owner_governance_policies"

        validates :version, :status, :addition_rule, :removal_rule, :rules, :effective_from,
          presence: true
        validates :status, inclusion: { in: %w[provisional approved retired] }
      end
    end
  end
end
