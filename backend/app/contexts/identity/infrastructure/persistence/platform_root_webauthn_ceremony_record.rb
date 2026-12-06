module Identity
  module Infrastructure
    module Persistence
      class PlatformRootWebauthnCeremonyRecord < ApplicationRecord
        self.table_name = "platform_root_webauthn_ceremonies"

        validates :platform_root_identity_id, :purpose, :challenge, :policy_version, :expires_at,
          presence: true
      end
    end
  end
end
