module Identity
  module Infrastructure
    module Persistence
      class OwnerIdentityRecord < ApplicationRecord
        self.table_name = "owner_identities"

        has_secure_password validations: false

        has_many :credentials,
          class_name: "Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord",
          foreign_key: :owner_identity_id,
          inverse_of: :owner_identity,
          dependent: :restrict_with_exception
        has_many :memberships,
          class_name: "Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord",
          foreign_key: :owner_identity_id,
          inverse_of: :owner_identity,
          dependent: :restrict_with_exception
        has_many :authentication_sessions,
          class_name: "Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord",
          foreign_key: :owner_identity_id,
          dependent: :restrict_with_exception
        has_many :recovery_grants,
          class_name: "Identity::Infrastructure::Persistence::OwnerRecoveryGrantRecord",
          foreign_key: :owner_identity_id,
          dependent: :restrict_with_exception

        has_one :brand_assignment,
          class_name: "Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord",
          foreign_key: :owner_identity_id,
          inverse_of: :owner_identity,
          dependent: :restrict_with_exception

        validates :display_name, :status, presence: true
        validates :email, length: { maximum: 254 }, allow_nil: true
        validates :status, inclusion: { in: %w[invited active suspended revoked] }
        validates :owner_code,
          presence: true,
          format: { with: /\A[A-Za-z0-9][A-Za-z0-9._-]{2,99}\z/ },
          if: :owner_code_attribute_available?
        validates :failed_password_attempts,
          numericality: { only_integer: true, greater_than_or_equal_to: 0 },
          if: :failed_password_attempts_attribute_available?

        before_validation :populate_legacy_owner_code, on: :create
        after_update :revoke_sessions_after_password_change,
          if: :password_digest_changed_for_session_revocation?

        private

        def populate_legacy_owner_code
          return unless owner_code_attribute_available?

          self.owner_code ||= "owner-#{SecureRandom.hex(6)}"
        end

        def owner_code_attribute_available?
          has_attribute?(:owner_code)
        end

        def failed_password_attempts_attribute_available?
          has_attribute?(:failed_password_attempts)
        end

        def password_digest_changed_for_session_revocation?
          has_attribute?(:password_digest) && saved_change_to_attribute?(:password_digest)
        end

        def revoke_sessions_after_password_change
          authentication_sessions.where(revoked_at: nil).update_all(
            revoked_at: Time.current,
            revocation_reason: "password_changed",
            updated_at: Time.current
          )
        end
      end
    end
  end
end
