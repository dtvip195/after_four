module Identity
  module Infrastructure
    module Persistence
      class BusinessWebauthnCeremonyRecord < ApplicationRecord
        self.table_name = "business_webauthn_ceremonies"

        validates :user_id, :organization_id, :purpose, :challenge, :expires_at, presence: true
      end
    end
  end
end
