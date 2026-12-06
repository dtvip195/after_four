module Identity
  module Infrastructure
    module Persistence
      class OwnerWebauthnCeremonyRecord < ApplicationRecord
        self.table_name = "owner_webauthn_ceremonies"

        validates :owner_identity_id, :purpose, :challenge, :expires_at, presence: true
      end
    end
  end
end
