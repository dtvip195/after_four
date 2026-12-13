module Identity
  module Infrastructure
    module Persistence
      class BusinessWebauthnAccountRecord < ApplicationRecord
        self.table_name = "business_webauthn_accounts"
        self.primary_key = "user_id"

        validates :user_id, :user_handle, presence: true
      end
    end
  end
end
