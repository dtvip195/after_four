module Identity
  module Infrastructure
    module Persistence
      class AuthenticationSessionRecord < ApplicationRecord
        self.table_name = "authentication_sessions"

        belongs_to :user,
          class_name: "Identity::Infrastructure::Persistence::UserRecord",
          inverse_of: :authentication_sessions

        has_many :mfa_assurances,
          class_name: "Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord",
          foreign_key: :session_id,
          inverse_of: :authentication_session,
          dependent: :restrict_with_exception

        validates :secret_verifier_digest, :csrf_verifier_digest,
          format: { with: /\A[0-9a-f]{64}\z/ }
        validates :authenticated_at, :last_seen_at, :idle_expires_at, :absolute_expires_at,
          :brand_id, :security_version, presence: true

        before_validation :populate_retained_brand_scope, on: :create

        private

        def populate_retained_brand_scope
          self.brand_id ||= user&.brand_id
          self.security_version ||= user&.security_version
        end
      end
    end
  end
end
