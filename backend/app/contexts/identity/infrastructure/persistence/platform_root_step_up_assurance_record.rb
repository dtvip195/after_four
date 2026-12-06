module Identity
  module Infrastructure
    module Persistence
      class PlatformRootStepUpAssuranceRecord < ApplicationRecord
        self.table_name = "platform_root_step_up_assurances"

        validates :platform_root_identity_id, :session_id, :credential_id, :action_code,
          :verified_at, :expires_at, :policy_version, presence: true
      end
    end
  end
end
