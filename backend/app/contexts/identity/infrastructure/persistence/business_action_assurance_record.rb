module Identity
  module Infrastructure
    module Persistence
      class BusinessActionAssuranceRecord < ApplicationRecord
        self.table_name = "business_action_assurances"

        validates :ceremony_id, :credential_id, :user_id, :session_id, :organization_id,
          :branch_id, :action_code, :resource_type, :resource_reference,
          :approval_decision, :intent_digest, :verified_at, :expires_at,
          presence: true
      end
    end
  end
end
