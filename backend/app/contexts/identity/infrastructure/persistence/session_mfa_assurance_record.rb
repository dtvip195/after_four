module Identity
  module Infrastructure
    module Persistence
      class SessionMfaAssuranceRecord < ApplicationRecord
        self.table_name = "session_mfa_assurances"

        belongs_to :authentication_session,
          class_name: "Identity::Infrastructure::Persistence::AuthenticationSessionRecord",
          foreign_key: :session_id,
          inverse_of: :mfa_assurances

        validates :user_id, :organization_id, :action_code, :factor_class,
          :verified_at, :expires_at, presence: true
      end
    end
  end
end
