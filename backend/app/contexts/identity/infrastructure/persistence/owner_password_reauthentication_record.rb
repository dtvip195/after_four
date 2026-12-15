module Identity
  module Infrastructure
    module Persistence
      class OwnerPasswordReauthenticationRecord < ApplicationRecord
        self.table_name = "owner_password_reauthentications"

        belongs_to :owner_identity,
          class_name: "Identity::Infrastructure::Persistence::OwnerIdentityRecord"
        belongs_to :owner_authentication_session,
          class_name: "Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord"

        validates :action_code, :verified_at, :expires_at, presence: true
      end
    end
  end
end
