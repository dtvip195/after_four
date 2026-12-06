module Identity
  module Infrastructure
    module Persistence
      class OwnerMembershipDecisionRecord < ApplicationRecord
        self.table_name = "owner_membership_decisions"

        validates :proposal_id, :decider_type, :decider_id, :decision, :reason,
          :assurance_level, :decided_at, presence: true
        validates :authentication_session_id, presence: true,
          unless: -> { assurance_level == "legacy_unrecorded" }
      end
    end
  end
end
