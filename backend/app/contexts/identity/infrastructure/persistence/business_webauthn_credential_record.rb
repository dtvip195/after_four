module Identity
  module Infrastructure
    module Persistence
      class BusinessWebauthnCredentialRecord < ApplicationRecord
        self.table_name = "business_webauthn_credentials"

        validates :user_id, :credential_id, :public_key, :nickname, presence: true
        validates :sign_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
      end
    end
  end
end
